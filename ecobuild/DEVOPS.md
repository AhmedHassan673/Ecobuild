# EcoBuild — DevOps Semester Project

**Zero manual setup:** one command (Windows PowerShell, or AWS CloudShell) creates both servers, and they configure themselves.

Full CI/CD for the EcoBuild 3-tier web app: **Git → Jenkins → SonarQube + Trivy → Docker → Kubernetes (Minikube) → Selenium**, with the infrastructure built by **Terraform**, configured by **Ansible**, and watched by **Prometheus + Grafana** on a separate server.

---

## 1. Architecture

```
  Your PC (PowerShell): deploy.ps1  ──►  Terraform creates both EC2s
                                   │
        GitHub repo ── push ──┐    │
                              ▼    ▼
┌──────────────────── MASTER EC2 (t3.large) ────────────────────┐
│  First boot: clones repo → runs Ansible for BOTH servers       │
│                                                                │
│  Jenkins pipeline: lint → build → deploy → smoke → Selenium    │
│  Docker · Trivy client · node-exporter                         │
│                                                                │
│  Minikube (namespace ecobuild) — the 3-tier app                │
│   Tier 1 frontend (Nginx ×2) → Tier 2 backend (PHP)            │
│                              → Tier 3 db (MySQL + volume)      │
│  Host Nginx :80 ──► app                                        │
└───────────────┬────────────────────────────────▲───────────────┘
  code analysis │  image scans                    │ metrics scrape
                ▼                                 │
┌──────────────── TOOLS EC2 (t3.medium) ──────────┴──────────────┐
│  SECURITY:   SonarQube :9000 (+ Postgres)                      │
│              Trivy server :4954 (vulnerability database)       │
│  MONITORING: Prometheus :9090 (master + tools + Jenkins + app) │
│              Grafana :3000 (EcoBuild dashboard)                │
└────────────────────────────────────────────────────────────────┘
```

**Master:** code, build, deployment, automation, and the running app.
**Tools:** monitoring (Prometheus, Grafana) and security (SonarQube, Trivy).

## 2. How each requirement is met

| Requirement | Where |
|---|---|
| Full CI/CD pipeline | `Jenkinsfile` — 9 stages, runs on every push, auto-rollback on failure |
| 3-tier application | `k8s/30-frontend.yaml` (Nginx), `k8s/20-backend.yaml` (PHP), `k8s/10-mysql.yaml` (MySQL) |
| Automated run + deployment | Servers created and configured with no manual steps; the Jenkins job (JCasC + Job DSL) is triggered by GitHub webhook / SCM polling |
| Automated testing | PHP lint, K8s server dry-run, API smoke tests (all 3 tiers), Selenium UI tests — results in Jenkins *Tests* tab |
| Minikube configured with Ansible | `ansible/roles/minikube` — installs kubectl + minikube, starts cluster, enables addons, namespace, DB Secret, boot service |
| Selenium on a small patch | `tests/selenium/` — 8 tests on the auth flow and the **leaderboard patch** (see §7a), screenshots on failure |
| Git | GitHub repo + webhook trigger |
| Docker | `Ecobuild/Dockerfile`, `Ecobuild/Dockerfile.frontend`, `tests/selenium/Dockerfile` |
| Kubernetes | `k8s/` manifests with probes, resource limits, PVC, Secret, ConfigMap |
| Terraform | `terraform/` — creates the master + tools EC2s, Elastic IPs, security groups, SSH key and all passwords; passes a first-boot script to the master |
| Ansible | `ansible/site.yml` + 12 roles — started automatically on the master's first boot; configures the master locally and the tools server over SSH |
| Prometheus + Grafana (separate instance) | `ansible/roles/monitoring` — runs on the tools EC2 |
| **Bonus:** SonarQube | Runs on the tools EC2; Ansible sets the admin password and gives Jenkins a token automatically; quality gate checked in the pipeline |
| **Bonus:** Trivy | Trivy **server** on the tools EC2 (vulnerability DB); Jenkins uses a thin client to scan files and both app images; reports archived |

**Server split:** Jenkins, Docker, Minikube, the app and Ansible run on the master. Prometheus, Grafana, SonarQube and Trivy run on the tools server. Both servers have node-exporter, so both are monitored.

## 3. Repository layout

```
Jenkinsfile                 CI/CD pipeline
sonar-project.properties    SonarQube project settings
Ecobuild/                   the app (HTML frontend, php/ backend, database/init.sql)
  php/metrics.php           NEW — Prometheus metrics endpoint (app + DB health, user counts)
k8s/                        Kubernetes manifests for the 3 tiers
terraform/                  AWS infrastructure (+ templates/master-setup.sh.tftpl = first-boot script)
ansible/                    server configuration (site.yml, group_vars/all.yml, roles/)
tests/selenium/             Selenium UI tests (run in a Docker container)
scripts/deploy.ps1          THE one command (Windows PowerShell): terraform apply → servers self-configure
scripts/status.ps1          shows the automatic setup progress (-Follow, -Retry)
scripts/destroy.ps1         deletes everything
scripts/*.sh                the same three scripts for AWS CloudShell / Linux
```

## 4. Setup: step by step

Your PC only runs **Terraform** (to create the servers). Ansible, Jenkins and everything else run on AWS, so you don't need WSL.

### Before you start (one time)
1. Push the DevOps files to the GitHub repo (the master clones it on boot).
2. Create an AWS access key: **AWS console → IAM → Users → your user → Security credentials → Create access key → Command Line Interface (CLI)**. Copy both keys.
   - Signed in as root? Create an IAM user with `AdministratorAccess` first, then make the key for that user.

### Deploy (Windows PowerShell)
1. Open **PowerShell** (Start menu → type `PowerShell`).
2. Download the project:
   ```powershell
   winget install --id Git.Git -e        # skip if you already have Git, then reopen PowerShell
   git clone https://github.com/AhmedHassan673/Ecobuild.git
   cd Ecobuild
   ```
3. Start everything:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1
   ```
4. The first time, it installs Terraform and the AWS CLI, then asks for:
   - **Access key ID** and **Secret access key**: paste the keys from step 2 above.
   - **Region**: e.g. `ap-south-1` (Mumbai) or `eu-north-1` (Stockholm).
   - **Output format**: `json`
5. Wait ~3 minutes. It prints the **URLs and passwords** and saves them in `ecobuild-credentials.txt` in your user folder.
6. Wait ~25 minutes while the servers configure themselves. You can close PowerShell.
7. Check progress any time:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\status.ps1           # add -Follow to stream
   ```
8. When it says **Setup COMPLETE**, open Jenkins. The first pipeline run starts by itself.

> **AWS CloudShell or Linux instead?** Same flow with the bash scripts: `./scripts/deploy.sh`, `./scripts/status.sh`, `./scripts/destroy.sh`. CloudShell isn't available on new AWS accounts until verification finishes.

### Your URLs

| Service | URL | Login |
|---|---|---|
| EcoBuild app | `http://MASTER_IP/` | sign up in the app |
| Jenkins | `http://MASTER_IP:8080/` | `admin` + password from `ecobuild-credentials.txt` |
| SonarQube | `http://TOOLS_IP:9000/` | `admin` + password from the file |
| Grafana | `http://TOOLS_IP:3000/` | `admin` + password from the file |
| Prometheus | `http://TOOLS_IP:9090/` | — |

To see the passwords again, open `ecobuild-credentials.txt` in your user folder (`notepad $HOME\ecobuild-credentials.txt`).

### Optional
- **Instant builds:** GitHub repo → Settings → Webhooks → Add → URL `http://MASTER_IP:8080/github-webhook/`, type `application/json`.
- **Bigger servers / your own fork / restrict access to your IP:** copy `terraform\terraform.tfvars.example` to `terraform\terraform.tfvars`, edit it, and run `deploy.ps1` again.

## 5. What happens automatically

1. **Terraform** (on your PC) creates the SSH key, passwords, security groups, Elastic IPs, the tools EC2 and the master EC2.
2. **Master first boot** installs Git + Ansible, clones the repo, writes the inventory and passwords.
3. **Ansible → both servers:** swap, Docker, node-exporter.
4. **Ansible → master:** Jenkins (stopped for now), Minikube, Nginx entry point.
5. **Ansible → tools:** SonarQube (password + Jenkins token), Trivy server, Prometheus, Grafana.
6. **Ansible → master:** Trivy client, then Jenkins with its pipeline job.
7. **Jenkins** polls GitHub and runs the first build: lint → Sonar → build → Trivy → deploy → tests.

## 6. Demo script for the evaluation

1. **Terraform:** in PowerShell run `terraform -chdir=terraform state list` and `terraform -chdir=terraform output`; show both instances in the AWS console.
2. **Ansible:** show `ansible/roles/minikube/tasks/main.yml`; SSH to the master (`ssh -i terraform/ecobuild-key.pem ubuntu@MASTER_IP`) and run `k get nodes` and `k -n ecobuild get all` (`k` is an alias Ansible created).
3. **Make a small change** (e.g. edit text in `Ecobuild/index.html`), `git commit` and `git push`.
4. **Jenkins:** the `ecobuild-cicd` job starts by itself. Walk through the Stage View; open the **Tests** tab (Selenium results) and the archived Trivy reports.
5. **SonarQube** (tools server): open the `EcoBuild` project to show issues and the quality gate. Mention that Trivy's server runs on the same machine.
6. **App:** refresh `http://MASTER_IP/` to show the change is live; sign up and log in.
7. **Grafana:** open the *EcoBuild — DevOps Overview* dashboard: app/DB status, user count going up after your signup, CPU/memory of both servers, last pipeline result. In Prometheus, open *Status → Targets* (all UP) and *Alerts*.
8. **Self-healing:** `k -n ecobuild delete pod -l tier=frontend` and watch Kubernetes recreate the pods.
9. **Rollback (optional):** push a broken PHP file; the lint stage fails and the running app is untouched.

## 7. What the pipeline does

| # | Stage | Details |
|---|---|---|
| 1 | Checkout | Pulls the commit that triggered the build |
| 2 | Static Checks (parallel) | `php -l` on every backend file · `kubectl apply --dry-run=server` on all manifests · `trivy fs` (vulnerabilities, leaked secrets, Dockerfile/K8s misconfigurations) |
| 3 | SonarQube Analysis | Sent to SonarQube on the tools server; waits for the quality gate (failure → UNSTABLE) |
| 4 | Build Docker Images | `ecobuild-frontend:<build#>` and `ecobuild-backend:<build#>` |
| 5 | Trivy Image Scan | Client on the master, server on tools; CRITICAL/HIGH CVE reports; tick *FAIL_ON_CRITICAL_CVES* in "Build with Parameters" to make it blocking |
| 6 | Load into Minikube | `minikube image load` (no external registry needed) |
| 7 | Deploy to Kubernetes | DB schema ConfigMap, apply 3 tiers, wait for every rollout |
| 8 | API Smoke Tests | Checks each tier through the public entry point (frontend page, PHP session API, DB via metrics, leaderboard JSON) |
| 9 | Selenium UI Tests | Headless Chrome: landing page, sign-up validation, sign-up, duplicate user, wrong password, login redirect, leaderboard render, leaderboard filter |
| — | post | Archives reports; on success cleans old images; on failure after deploying, prints diagnostics and runs `kubectl rollout undo` |

## 7a. The patch tested by Selenium

While writing the tests, `test_07` exposed a real bug: `leaderboard.html` called `load('score')` on page load and used the browser's global `event` to highlight the active filter. On page load that event's target is `document`, which has no `classList`, so the script crashed and the board stayed on **"Loading..."** forever.

The patch passes the clicked button into `load(sort, btn)` and falls back to the first filter button. `test_07_leaderboard_renders` and `test_08_leaderboard_filter_switch` are the regression tests for it. In the viva you can demo it: revert the patch, push, and watch the Selenium stage fail; restore it and the pipeline goes green.

## 8. Cost and clean-up

1. Master (t3.large) + tools (t3.medium) cost about **US$0.14/hour** (~$3.30/day) in Mumbai.
2. To pause: stop both instances in the EC2 console. Everything restarts on boot, and the IPs stay the same.
3. After the evaluation, run this in PowerShell (inside the `Ecobuild` folder):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\destroy.ps1
   ```
   This deletes both servers and everything else, so billing stops.

## 9. Troubleshooting

| Problem | Fix |
|---|---|
| `status.ps1` says **FAILED** | Read the last lines it shows, then run `status.ps1 -Retry` |
| Status stuck on "still booting" | Wait 2–3 minutes; a new EC2 takes time to start |
| Git clone failed in the log | The DevOps files aren't pushed to the repo yet, or the repo is private. Push them, then `-Retry` |
| Pipeline slow / pods Pending | Set `master_instance_type = "t3.xlarge"` in `terraform.tfvars`, run `destroy.sh` then `deploy.sh` |
| SonarQube slow or restarting | Set `tools_instance_type = "t3.large"` in `terraform.tfvars`, run `destroy.sh` then `deploy.sh` |
| Trivy stage: connection refused | Check the server on the tools EC2: `ssh -i terraform/ecobuild-key.pem ubuntu@TOOLS_IP docker logs trivy-server` |
| App shows 502 after a reboot | Minikube needs ~1 minute to start; wait and refresh |
| Need a fresh database | On the master: `k -n ecobuild delete statefulset db && k -n ecobuild delete pvc data-db-0`, then rebuild in Jenkins |
| Grafana "Last pipeline result" empty | It appears after the first finished build |
| "terraform not found" right after install | Close PowerShell, open a new one, run `deploy.ps1` again |
| "running scripts is disabled" | Use the full command: `powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1` |
| CloudShell: "account verification in progress" | Normal for new AWS accounts (up to 2 days). Use the PowerShell steps instead |
| `InstanceLimitExceeded` / vCPU limit | New accounts can have low limits: Service Quotas → EC2 → *Running On-Demand Standard instances* → request 8 vCPUs |

> Trivy is pinned to **0.69.3** on purpose: versions 0.69.4–0.69.6 were malicious builds from the March 2026 Trivy supply-chain attack (CVE-2026-33634). Don't change it to `latest`.
