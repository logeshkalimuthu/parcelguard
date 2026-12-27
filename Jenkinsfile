pipeline {
  agent any
  options {
    skipDefaultCheckout(true)
    disableConcurrentBuilds()
    timeout(time: 20, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '10'))
  }
  parameters {
    booleanParam(name: 'RELEASE_TO_ECR', defaultValue: false,
      description: 'Only on the trusted Linux release agent after AWS spend approval')
  }
  stages {
    stage('Checkout') {
      steps {
        git branch: 'main', url: 'https://github.com/logeshkalimuthu/parcelguard.git'
        script {
          if (isUnix()) {
            env.GIT_COMMIT = sh(script: 'git rev-parse HEAD', returnStdout: true).trim()
          }
        }
      }
    }
    stage('Test and verify') {
      steps {
        script {
          if (isUnix()) {
            sh 'python3 -m venv .venv && .venv/bin/python -m pip install -r requirements.txt && .venv/bin/python -m pip check && .venv/bin/python -m unittest -v && .venv/bin/python build_demo.py'
          } else {
            bat 'uv venv --allow-existing .venv --python 3.14 && uv pip install --python .venv/Scripts/python.exe -r requirements.txt && uv pip check --python .venv/Scripts/python.exe && .venv\\Scripts\\python.exe -m unittest -v && .venv\\Scripts\\python.exe build_demo.py'
          }
        }
      }
    }
    stage('Policy checks') {
      steps {
        script {
          if (isUnix()) {
            sh 'helm lint deploy/chart && gitleaks git --redact --no-banner && pip-audit -r requirements.txt --no-deps --disable-pip'
          } else {
            bat 'helm lint deploy/chart && gitleaks git --redact --no-banner && pip-audit -r requirements.txt --no-deps --disable-pip'
          }
          if (fileExists('infra/main.tf')) {
            def check = 'terraform -chdir=infra init -backend=false -input=false && terraform -chdir=infra validate && terraform -chdir=infra test'
            if (isUnix()) { sh check } else { bat check }
          }
        }
      }
    }
    stage('Build and scan container') {
      when { expression { isUnix() } }
      steps {
        sh '''
          set -eu
          docker build --build-arg VERSION="$GIT_COMMIT" -t "parcelguard:$GIT_COMMIT" .
          trivy image --exit-code 1 --ignore-unfixed --severity HIGH,CRITICAL "parcelguard:$GIT_COMMIT"
          trivy image --format cyclonedx --output sbom.json "parcelguard:$GIT_COMMIT"
        '''
        archiveArtifacts artifacts: 'sbom.json', fingerprint: true
      }
    }
    stage('Publish ECR release proposal') {
      when { expression { params.RELEASE_TO_ECR } }
      steps {
        script { if (!isUnix()) { error 'Use the trusted Linux release agent' } }
        sh 'bash scripts/release.sh'
        archiveArtifacts artifacts: 'release.yaml', fingerprint: true
      }
    }
  }
}
