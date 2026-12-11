
pipeline {
    agent any

    options {
        timestamps()
    }

    environment {
        ENV_FILE = '/opt/ecobuild/Ecobuild/.env'
        PROD_COMPOSE = '/opt/ecobuild/Ecobuild/docker-compose.prod.yml'
    }

    stages {
        stage('Validate Configuration') {
            steps {
                dir('Ecobuild') {
                    sh '''
                        test -f "$ENV_FILE"
                        docker compose --env-file "$ENV_FILE" \
                          -f docker-compose.yml \
                          -f "$PROD_COMPOSE" config --quiet
                    '''
                }
            }
        }

        stage('PHP Syntax Test') {
            steps {
                dir('Ecobuild') {
                    sh '''
                        docker run --rm \
                          -v "$PWD/php:/var/www/html" \
                          php:8.3-apache \
                          sh -c 'find /var/www/html -name "*.php" -exec php -l {} \\;'
                    '''
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                dir('Ecobuild') {
                    sh '''
                        docker compose --env-file "$ENV_FILE" \
                          -f docker-compose.yml \
                          -f "$PROD_COMPOSE" build
                    '''
                }
            }
        }

        stage('Deploy Application') {
            steps {
                dir('Ecobuild') {
                    sh '''
                        docker compose --env-file "$ENV_FILE" \
                          -f docker-compose.yml \
                          -f "$PROD_COMPOSE" up -d
                    '''
                }
            }
        }

        stage('Verify Deployment') {
            steps {
                sh '''
                    curl --fail --silent --show-error \
                      http://127.0.0.1/ > /dev/null
                '''
            }
        }
    }

    post {
        success {
            echo 'EcoBuild CI/CD completed successfully!'
        }
        failure {
            echo 'EcoBuild pipeline failed. Check the stage logs.'
        }
    }
}

