# ---------------------------------------------------------------------------
# EcoBuild DevOps infrastructure — fully automatic.
#
#   master EC2 : Jenkins, Docker, Minikube (3-tier app), Git, Ansible
#   tools  EC2 : Prometheus, Grafana, SonarQube, Trivy server
#
#   terraform apply  →  both EC2s + firewall + SSH key + random passwords
#   master first boot (cloud-init) →  clones the repo and runs Ansible, which
#                       configures the master itself and the tools EC2
#   Jenkins (created by Ansible) → runs the CI/CD pipeline on its own
# ---------------------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

# Ubuntu 24.04 LTS (Canonical's official AMI)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ---------------------------------------------------- Generated passwords ---
# Character set avoids $ ' " \ so values are safe in YAML, shell and Jenkins JCasC.
locals {
  safe_special = "!#%*-_=+"
}

resource "random_password" "jenkins" {
  length           = 18
  override_special = local.safe_special
  min_special      = 1
}

resource "random_password" "sonar_admin" { # SonarQube: 12+ chars, upper/lower/digit/symbol
  length           = 20
  override_special = local.safe_special
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "random_password" "sonar_db" {
  length  = 24
  special = false
}

resource "random_password" "mysql" {
  length  = 24
  special = false
}

resource "random_password" "mysql_root" {
  length  = 24
  special = false
}

resource "random_password" "trivy_token" { # shared secret: Trivy client (master) ↔ server (tools)
  length  = 32
  special = false
}

resource "random_password" "grafana" {
  length           = 18
  override_special = local.safe_special
  min_special      = 1
}

# ---------------------------------------------------------------- SSH key ---
# One key for both servers: the master uses it to run Ansible on the tools server,
# and you can use it from CloudShell (./scripts/status.sh).
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "deployer" {
  key_name   = "${var.project_name}-key"
  public_key = tls_private_key.ssh.public_key_openssh
}

resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.module}/${var.project_name}-key.pem"
  file_permission = "0600"
}

# -------------------------------------------------------- Security groups ---
resource "aws_security_group" "tools" {
  name        = "${var.project_name}-tools-sg"
  description = "Monitoring (Prometheus, Grafana) and security (SonarQube, Trivy)"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Grafana"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "Prometheus UI"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "SonarQube UI"
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "SonarQube analysis upload from Jenkins on the master (inside the VPC)"
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.default.cidr_block]
  }

  ingress {
    description = "Trivy server (from Jenkins on the master, inside the VPC)"
    from_port   = 4954
    to_port     = 4954
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.default.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-tools-sg" }
}

resource "aws_security_group" "master" {
  name        = "${var.project_name}-master-sg"
  description = "Jenkins and the EcoBuild app"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "EcoBuild app (public)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Jenkins UI + GitHub webhooks"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Prometheus scraping node-exporter (from the tools server, inside the VPC)"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.default.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-master-sg" }
}

# ----------------------------------------------------------- Elastic IPs ---
# Allocated first so the master's boot script already knows both addresses.
resource "aws_eip" "master" {
  domain = "vpc"
  tags   = { Name = "${var.project_name}-master-eip" }
}

resource "aws_eip" "tools" {
  domain = "vpc"
  tags   = { Name = "${var.project_name}-tools-eip" }
}

# -------------------------------------------- Tools EC2 (monitoring + security) ---
resource "aws_instance" "tools" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.tools_instance_type
  key_name               = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.tools.id]

  root_block_device {
    volume_size = var.tools_disk_gb
    volume_type = "gp3"
  }

  tags = { Name = "${var.project_name}-tools", Role = "monitoring-security" }
}

resource "aws_eip_association" "tools" {
  instance_id   = aws_instance.tools.id
  allocation_id = aws_eip.tools.id
}

# ------------------------------------------------------------- Master EC2 ---
resource "aws_instance" "master" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.master_instance_type
  key_name               = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.master.id]

  root_block_device {
    volume_size = var.master_disk_gb
    volume_type = "gp3"
  }

  # First-boot automation: clone repo → write inventory + secrets → run Ansible
  # (CR characters are stripped in case the repo was cloned on Windows)
  user_data = replace(templatefile("${path.module}/templates/master-setup.sh.tftpl", {
    repo_url              = var.repo_url
    repo_branch           = var.repo_branch
    private_key           = tls_private_key.ssh.private_key_pem
    master_public_ip      = aws_eip.master.public_ip
    tools_public_ip       = aws_eip.tools.public_ip
    tools_private_ip      = aws_instance.tools.private_ip
    jenkins_password      = random_password.jenkins.result
    sonar_admin_password  = random_password.sonar_admin.result
    sonar_db_password     = random_password.sonar_db.result
    mysql_password        = random_password.mysql.result
    mysql_root_password   = random_password.mysql_root.result
    grafana_password      = random_password.grafana.result
    trivy_token           = random_password.trivy_token.result
  }), "\r", "")

  tags = { Name = "${var.project_name}-master", Role = "master" }

  depends_on = [aws_eip_association.tools]
}

resource "aws_eip_association" "master" {
  instance_id   = aws_instance.master.id
  allocation_id = aws_eip.master.id
}
