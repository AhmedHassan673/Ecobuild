variable "aws_region" {
  description = "AWS region (deploy.sh uses CloudShell's region automatically)"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix for all resource names"
  type        = string
  default     = "ecobuild"
}

variable "repo_url" {
  description = "Git repository the master clones and Jenkins builds (must contain this DevOps setup)"
  type        = string
  default     = "https://github.com/AhmedHassan673/Ecobuild.git"
}

variable "repo_branch" {
  type    = string
  default = "main"
}

variable "master_instance_type" {
  description = "Master runs Jenkins + Docker builds + Minikube (the app); needs >= 8 GB RAM"
  type        = string
  default     = "t3.large"
}

variable "tools_instance_type" {
  description = "Tools server runs Prometheus, Grafana, SonarQube (+Postgres) and the Trivy server; needs >= 4 GB RAM"
  type        = string
  default     = "t3.medium"
}

variable "master_disk_gb" {
  type    = number
  default = 40
}

variable "tools_disk_gb" {
  type    = number
  default = 30
}

variable "admin_cidr" {
  description = "Who may open SonarQube, Grafana and Prometheus. Default: anyone (all are password-protected). Use x.x.x.x/32 to restrict."
  type        = string
  default     = "0.0.0.0/0"
}
