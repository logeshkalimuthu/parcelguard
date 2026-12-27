#!/usr/bin/env bash
# This script is run only on a trusted Jenkins release agent with an IAM role.
set -euo pipefail
: "${ECR_REPOSITORY:?Set the Terraform repository_url output}"
: "${GIT_COMMIT:?Jenkins Git plugin must supply the commit}"
[[ "$ECR_REPOSITORY" =~ ^[0-9]{12}\.dkr\.ecr\.us-east-1\.amazonaws\.com/parcelguard$ ]]
[[ "$GIT_COMMIT" == "$(git rev-parse HEAD)" ]]
export AWS_DEFAULT_REGION=us-east-1
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -f "$DOCKER_CONFIG/config.json"; rmdir "$DOCKER_CONFIG" || true' EXIT
aws ecr get-login-password | docker login --username AWS --password-stdin "${ECR_REPOSITORY%/*}"
if ! aws ecr describe-images --repository-name parcelguard --image-ids imageTag="$GIT_COMMIT" >/dev/null 2>&1; then
  docker tag "parcelguard:$GIT_COMMIT" "$ECR_REPOSITORY:$GIT_COMMIT"
  docker push "$ECR_REPOSITORY:$GIT_COMMIT"
fi
digest=$(aws ecr describe-images --repository-name parcelguard --image-ids imageTag="$GIT_COMMIT" --query 'imageDetails[0].imageDigest' --output text)
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
candidate="$ECR_REPOSITORY@$digest"
# Hold the verifier at the last reviewed release unless explicitly bootstrapping.
if [[ -f deploy/chart/eks.yaml ]]; then
  : "${APPROVED_VERIFIER:?Set a reviewed verifier digest independently of the candidate}"
fi
verifier="${APPROVED_VERIFIER:-$candidate}"
[[ "$verifier" == "$ECR_REPOSITORY@"* && "${verifier#*@}" =~ ^sha256:[0-9a-f]{64}$ ]]
printf 'image: "%s"\nverifier: "%s"\nrevision: "%s"\nmonitor: true\n' "$candidate" "$verifier" "$GIT_COMMIT" > release.yaml
helm lint deploy/chart -f release.yaml
# With a repo-scoped GitHub App credential, propose the digest as a reviewed PR.
if [[ -n "${GH_TOKEN:-}" ]]; then
  branch="release/${GIT_COMMIT:0:12}"
  git switch -c "$branch"
  cp release.yaml deploy/chart/eks.yaml
  git add deploy/chart/eks.yaml
  git -c user.name=Jenkins -c user.email=jenkins@localhost commit -m "Promote ${GIT_COMMIT:0:12} by digest"
  git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push origin "$branch"
  gh pr create --base main --head "$branch" --title "Promote ${GIT_COMMIT:0:12}" --body "Review candidate and verifier digests before deploying."
fi
