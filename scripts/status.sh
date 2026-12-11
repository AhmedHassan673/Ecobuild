#!/usr/bin/env bash
# Shows the master's automatic setup progress.
#   ./scripts/status.sh            last lines of the setup log
#   ./scripts/status.sh --follow   stream the log live (Ctrl+C to stop)
#   ./scripts/status.sh --retry    run the Ansible setup again (if it failed)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/terraform/terraform.tfstate"
KEY="$ROOT/terraform/ecobuild-key.pem"
[ -f "$STATE" ] || { echo "Nothing deployed yet — run ./scripts/deploy.sh"; exit 1; }

IP=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["outputs"]["master_public_ip"]["value"])' "$STATE")
SSH=(ssh -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 "ubuntu@$IP")

case "${1:-}" in
  --follow)
    "${SSH[@]}" 'sudo tail -n 40 -f /var/log/ecobuild-setup.log' ;;
  --retry)
    "${SSH[@]}" 'cd ~/Ecobuild/ansible && git -C .. pull --ff-only && nohup ansible-playbook site.yml -e @secrets.yml > ~/ansible-retry.log 2>&1 &
                 echo "Setup restarted on the master. Follow it with: ssh ... tail -f ~/ansible-retry.log"' ;;
  *)
    if ! "${SSH[@]}" true 2>/dev/null; then
      echo "Master ($IP) is still booting — try again in a minute."; exit 0
    fi
    if "${SSH[@]}" 'test -f /var/lib/ecobuild-setup.done'; then
      echo "Setup COMPLETE. Open Jenkins: http://$IP:8080/  — app: http://$IP/"
    elif ! "${SSH[@]}" 'cloud-init status 2>/dev/null | grep -q running'; then
      echo "Setup FAILED. Last log lines:"; "${SSH[@]}" 'sudo tail -n 30 /var/log/ecobuild-setup.log'
      echo; echo "Fix the cause (or just retry): ./scripts/status.sh --retry"
    else
      echo "Setup IN PROGRESS. Last log lines:"; "${SSH[@]}" 'sudo tail -n 15 /var/log/ecobuild-setup.log 2>/dev/null || echo "(starting...)"'
    fi ;;
esac
