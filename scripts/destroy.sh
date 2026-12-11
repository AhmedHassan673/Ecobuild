#!/usr/bin/env bash
# Deletes BOTH EC2 instances and everything else Terraform created (stops billing).
# Run it from the same CloudShell / folder you ran deploy.sh in.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export TF_DATA_DIR=/tmp/ecobuild-terraform
export PATH="$HOME/bin:$PATH"

REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null || true)}}"
REGION="${REGION:-ap-south-1}"

terraform -chdir="$ROOT/terraform" init -input=false >/dev/null
terraform -chdir="$ROOT/terraform" destroy -input=false -auto-approve -var "aws_region=$REGION"
rm -f "$HOME/ecobuild-credentials.txt"
echo "Everything removed."
