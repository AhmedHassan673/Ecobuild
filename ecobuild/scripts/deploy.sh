#!/usr/bin/env bash
# =============================================================================
# EcoBuild — the ONE command that builds everything. Run it in AWS CloudShell
# (or any Linux shell with AWS credentials):
#
#   git clone https://github.com/AhmedHassan673/Ecobuild.git && cd Ecobuild
#   ./scripts/deploy.sh
#
# What happens, with no further input:
#   Terraform creates both EC2 instances, firewall, SSH key and passwords
#   → the master configures itself + the tools server with Ansible on
#     first boot → Jenkins starts the CI/CD pipeline automatically.
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/terraform"
# Providers are large; keep them in /tmp (CloudShell's home is limited to 1 GB).
export TF_DATA_DIR=/tmp/ecobuild-terraform
export PATH="$HOME/bin:$PATH"

# ---------------------------------------------------------- Terraform -------
if ! command -v terraform >/dev/null; then
  echo "==> Installing Terraform into ~/bin"
  ver=$(curl -fsS https://checkpoint-api.hashicorp.com/v1/check/terraform | python3 -c 'import sys,json;print(json.load(sys.stdin)["current_version"])' || echo "1.9.8")
  case "$(uname -m)" in aarch64|arm64) arch=arm64 ;; *) arch=amd64 ;; esac
  mkdir -p "$HOME/bin"
  curl -fsSL -o /tmp/terraform.zip "https://releases.hashicorp.com/terraform/${ver}/terraform_${ver}_linux_${arch}.zip"
  unzip -oq /tmp/terraform.zip -d "$HOME/bin" && rm -f /tmp/terraform.zip
  grep -q 'HOME/bin' "$HOME/.bashrc" 2>/dev/null || echo 'export PATH="$HOME/bin:$PATH"' >> "$HOME/.bashrc"
fi
terraform version | head -1

# --------------------------------------------------------- AWS account ------
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null || true)}}"
REGION="${REGION:-ap-south-1}"
aws sts get-caller-identity --query Arn --output text >/dev/null \
  || { echo "No AWS credentials. Run this in AWS CloudShell, or run 'aws configure' first."; exit 1; }
echo "==> Deploying to $REGION as $(aws sts get-caller-identity --query Arn --output text)"

# ------------------------------------------------------------ apply ---------
terraform -chdir="$TF_DIR" init -input=false -upgrade >/dev/null
terraform -chdir="$TF_DIR" apply -input=false -auto-approve -var "aws_region=$REGION"

# --------------------------------------------------------- summary ----------
CREDS="$HOME/ecobuild-credentials.txt"
{
  echo "EcoBuild — $(date)"
  terraform -chdir="$TF_DIR" output
  echo
  terraform -chdir="$TF_DIR" output -json credentials | python3 -c '
import json,sys
for svc,c in json.load(sys.stdin).items():
    print(f"{svc:10} user: {c[\"user\"]:6} password: {c[\"password\"]}")'
} | tee "$CREDS"
chmod 600 "$CREDS"

cat <<EOF

Infrastructure created. The servers are now configuring themselves
(about 20-25 minutes). Nothing else to do — Jenkins will build and deploy
the app automatically when setup finishes.

  Watch progress : ./scripts/status.sh          (add --follow to stream)
  Credentials    : saved in $CREDS
  Tear down      : ./scripts/destroy.sh
EOF
