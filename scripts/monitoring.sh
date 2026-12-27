#!/usr/bin/env bash
set -euo pipefail
: "${TARGET_CONTEXT:?Set TARGET_CONTEXT to the dedicated cluster context}"
test "$(kubectl config current-context)" = "$TARGET_CONTEXT"
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  openssl rand -hex 24 | tr -d '\n' | kubectl -n monitoring create secret generic grafana-admin --from-literal=admin-user=operator --from-file=admin-password=/dev/stdin
fi
kubectl apply -f monitoring/logs.yaml
kubectl -n monitoring create configmap shipping-dashboard --from-file=monitoring/dashboard.json --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -
helm upgrade --install metrics kube-prometheus-stack --repo https://prometheus-community.github.io/helm-charts \
  --version 96.11.0 -n monitoring -f monitoring/stack.yaml --wait --timeout 7m
kubectl -n monitoring rollout status deploy/logs --timeout=150s
