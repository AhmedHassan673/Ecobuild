// =============================================================================
// EcoBuild Ã¢â‚¬â€ CI/CD pipeline
// Runs on the master EC2 (Jenkins + Docker + Minikube), configured by Ansible.
// SonarQube and the Trivy server live on the separate tools EC2; their
// addresses are injected by Ansible (SONAR_HOST_URL env, trivy wrapper).
// Triggered automatically by GitHub push webhook / SCM polling (every 2 min).
//
//  Checkout Ã¢â€ â€™ Static checks (PHP lint, K8s dry-run, Trivy FS) Ã¢â€ â€™ SonarQube
//  Ã¢â€ â€™ Build images Ã¢â€ â€™ Trivy image scan Ã¢â€ â€™ Load into Minikube Ã¢â€ â€™ Deploy (K8s)
//  Ã¢â€ â€™ API smoke tests Ã¢â€ â€™ Selenium UI tests Ã¢â€ â€™ cleanup / rollback on failure
// =============================================================================
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '15'))
        timeout(time: 45, unit: 'MINUTES')
    }

    parameters {
        booleanParam(name: 'FAIL_ON_CRITICAL_CVES', defaultValue: false,
                     description: 'Fail the build if Trivy finds CRITICAL vulnerabilities in the images')
    }

    environment {
        APP_NS          = 'ecobuild'
        TAG             = "${env.BUILD_NUMBER}"
        FRONTEND_IMAGE  = "ecobuild-frontend:${env.BUILD_NUMBER}"
        BACKEND_IMAGE   = "ecobuild-backend:${env.BUILD_NUMBER}"
        APP_URL         = 'http://localhost'          // host Nginx Ã¢â€ â€™ Minikube NodePort
        REPORTS         = "${env.WORKSPACE}/reports"
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                sh '''
                    git log -1 --pretty="format:Commit %h by %an: %s"
                    mkdir -p "$REPORTS"
                '''
            }
        }

        stage('Static Checks') {
            parallel {
                stage('PHP Lint') {
                    steps {
                        sh '''
                            docker run --rm -v "$PWD/Ecobuild/php:/src:ro" php:8.3-cli \
                              sh -c 'status=0; for f in /src/*.php; do php -l "$f" || status=1; done; exit $status'
                        '''
                    }
                }
                stage('K8s Manifest Validation') {
                    steps {
                        sh '''
                            for f in k8s/*.yaml; do
                              sed "s/__TAG__/${TAG}/g" "$f" | kubectl apply --dry-run=server -f -
                            done
                        '''
                    }
                }
                stage('Trivy FS / Secrets / Misconfig') {
                    steps {
                        sh '''
                            trivy fs --scanners vuln,secret,misconfig \
                              --skip-dirs .sonar,.scannerwork,reports \
                              --severity HIGH,CRITICAL --exit-code 0 \
                              --format table --output reports/trivy-fs.txt .
                        '''
                    }
                }
            }
        }

        stage('SonarQube Analysis (tools server)') {
            steps {
                // Bonus stage: a failed quality gate marks the build UNSTABLE, not FAILED
                catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE') {
                    withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                        sh '''
                            docker run --rm --network host \
                              --user "$(id -u):$(id -g)" \
                              -e SONAR_USER_HOME=/usr/src/.sonar \
                              -e SONAR_TOKEN \
                              -v "$PWD:/usr/src" -w /usr/src \
                              sonarsource/sonar-scanner-cli \
                              -Dsonar.host.url="$SONAR_HOST_URL" -Dsonar.projectBaseDir=/usr/src -Dsonar.working.directory=/usr/src/.scannerwork \
                              -Dsonar.projectVersion="$TAG" \
                              -Dsonar.qualitygate.wait=true \
                              -Dsonar.qualitygate.timeout=300
                        '''
                    }
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                dir('Ecobuild') {
                    sh '''
                        docker build -t "$FRONTEND_IMAGE" -f Dockerfile.frontend .
                        docker build -t "$BACKEND_IMAGE"  -f Dockerfile .
                    '''
                }
            }
        }

        stage('Trivy Image Scan (tools server)') {
            steps {
                script {
                    def exitCode = params.FAIL_ON_CRITICAL_CVES ? '1' : '0'
                    sh """
                        trivy image --severity CRITICAL --exit-code ${exitCode} --ignore-unfixed \
                          --format table --output reports/trivy-frontend-critical.txt "\$FRONTEND_IMAGE"
                        trivy image --severity CRITICAL --exit-code ${exitCode} --ignore-unfixed \
                          --format table --output reports/trivy-backend-critical.txt "\$BACKEND_IMAGE"
                        trivy image --severity HIGH,CRITICAL --exit-code 0 \
                          --format table --output reports/trivy-frontend.txt "\$FRONTEND_IMAGE"
                        trivy image --severity HIGH,CRITICAL --exit-code 0 \
                          --format table --output reports/trivy-backend.txt "\$BACKEND_IMAGE"
                    """
                }
            }
        }

        stage('Load Images into Minikube') {
            steps {
                sh '''
                    minikube image load "$FRONTEND_IMAGE"
                    minikube image load "$BACKEND_IMAGE"
                '''
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                script { env.DEPLOY_STARTED = 'true' }   // enables automatic rollback on failure
                sh '''
                    kubectl apply -f k8s/00-namespace.yaml

                    # Database schema Ã¢â€ â€™ ConfigMap (mounted into MySQL's init directory)
                    kubectl -n "$APP_NS" create configmap ecobuild-db-init \
                      --from-file=init.sql=Ecobuild/database/init.sql \
                      --dry-run=client -o yaml | kubectl apply -f -

                    # Render image tags and apply all three tiers
                    for f in k8s/10-mysql.yaml k8s/20-backend.yaml k8s/30-frontend.yaml; do
                      sed "s/__TAG__/${TAG}/g" "$f" | kubectl apply -f -
                    done

                    kubectl -n "$APP_NS" rollout status statefulset/db      --timeout=300s
                    kubectl -n "$APP_NS" rollout status deployment/backend  --timeout=180s
                    kubectl -n "$APP_NS" rollout status deployment/frontend --timeout=180s
                    kubectl -n "$APP_NS" get pods -o wide
                '''
            }
        }

        stage('API Smoke Tests') {
            steps {
                sh '''
                    echo "Waiting for $APP_URL ..."
                    for i in $(seq 1 30); do
                      curl -fs -o /dev/null "$APP_URL/" && break
                      sleep 5
                    done

                    echo "1) Frontend tier serves the landing page"
                    curl -fsS --retry 10 --retry-delay 3 --retry-all-errors "$APP_URL/index.html" | grep -q "EcoBuild"

                    echo "2) Backend tier answers through the frontend proxy"
                    curl -fsS --retry 10 --retry-delay 3 --retry-all-errors "$APP_URL/php/check_session.php" | grep -q '"logged_in":false'

                    echo "3) Database tier reachable from the backend"
                    for i in $(seq 1 12); do
                      curl -fsS --retry 10 --retry-delay 3 --retry-all-errors "$APP_URL/php/metrics.php" | grep -q '^ecobuild_db_up 1' && break
                      [ "$i" = 12 ] && { echo "DB not reachable"; exit 1; }
                      sleep 5
                    done

                    echo "4) Leaderboard API returns a JSON array"
                    curl -fsS --retry 10 --retry-delay 3 --retry-all-errors "$APP_URL/php/get_leaderboard.php" | grep -q '^\\['

                    echo "All smoke tests passed"
                '''
            }
        }

        stage('Selenium UI Tests') {
            steps {
                sh '''
                    docker build -t ecobuild-selenium:latest tests/selenium
                    mkdir -p "$REPORTS/selenium"
                    docker run --rm --network host --shm-size=1g \
                      --user "$(id -u):$(id -g)" \
                      -e BASE_URL="$APP_URL" \
                      -v "$REPORTS/selenium:/reports" \
                      ecobuild-selenium:latest
                '''
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/selenium/*.xml'
                }
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true
        }
        success {
            sh '''
                # Free space: drop old EcoBuild images (keep the current build)
                docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^ecobuild-(frontend|backend):' \
                  | grep -v ":${TAG}$" | xargs -r docker rmi || true
                minikube ssh -- docker image prune -af >/dev/null 2>&1 || true
            '''
            echo "EcoBuild build #${env.BUILD_NUMBER} deployed and tested successfully."
        }
        failure {
            script {
                if (env.DEPLOY_STARTED == 'true') {
                    sh '''
                        echo "---- Diagnostics ----"
                        kubectl -n "$APP_NS" get pods -o wide || true
                        kubectl -n "$APP_NS" describe pods | tail -n 60 || true
                        echo "---- Rolling back to the previous working version ----"
                        kubectl -n "$APP_NS" rollout undo deployment/backend  || true
                        kubectl -n "$APP_NS" rollout undo deployment/frontend || true
                    '''
                } else {
                    echo 'Failed before deployment Ã¢â‚¬â€ the running application was not touched.'
                }
            }
        }
    }
}
