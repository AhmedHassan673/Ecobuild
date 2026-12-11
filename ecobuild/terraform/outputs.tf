output "app_url" {
  value = "http://${aws_eip.master.public_ip}/"
}

output "jenkins_url" {
  value = "http://${aws_eip.master.public_ip}:8080/"
}

output "sonarqube_url" {
  value = "http://${aws_eip.tools.public_ip}:9000/"
}

output "grafana_url" {
  value = "http://${aws_eip.tools.public_ip}:3000/"
}

output "prometheus_url" {
  value = "http://${aws_eip.tools.public_ip}:9090/"
}

output "master_public_ip" {
  value = aws_eip.master.public_ip
}

output "tools_public_ip" {
  value = aws_eip.tools.public_ip
}

output "credentials" {
  description = "Show with: terraform output -json credentials"
  sensitive   = true
  value = {
    jenkins   = { user = "admin", password = random_password.jenkins.result }
    sonarqube = { user = "admin", password = random_password.sonar_admin.result }
    grafana   = { user = "admin", password = random_password.grafana.result }
  }
}
