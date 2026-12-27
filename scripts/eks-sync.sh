#!/usr/bin/env bash
# Cluster bootstrap for a provisioned lab. Never creates the AWS infrastructure.
set -euo pipefail
: "${TARGET_CONTEXT:?Use the parcelguard EKS context}"
[[ "$(kubectl config current-context)" == "$TARGET_CONTEXT" ]]
[[ "$TARGET_CONTEXT" == arn:aws:eks:us-east-1:*:cluster/parcelguard ]]
test -f deploy/chart/eks.yaml
git diff --exit-code HEAD -- deploy/chart/eks.yaml
git ls-files --error-unmatch deploy/chart/eks.yaml
grep -Eq '^image: "[0-9]{12}\.dkr\.ecr\.us-east-1\.amazonaws\.com/parcelguard@sha256:[a-f0-9]{64}"$' deploy/chart/eks.yaml
helm lint deploy/chart -f deploy/chart/eks.yaml
bash scripts/bootstrap.sh
bash scripts/monitoring.sh
sed 's/valueFiles: \[values.yaml\]/valueFiles: [values.yaml, eks.yaml]/' deploy/gitops/application.yaml | kubectl apply -f -
kubectl -n argocd wait --for=jsonpath='{.status.sync.status}'=Synced application/parcelguard --timeout=240s
kubectl -n shipping wait --for=jsonpath='{.status.phase}'=Healthy rollout/quote --timeout=240s
kubectl -n shipping get pods,svc,hpa,analysisruns
