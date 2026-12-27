#!/usr/bin/env bash
set -euo pipefail
export TARGET_CONTEXT=kind-parcelguard
test "$(kubectl config current-context)" = "$TARGET_CONTEXT"
trap 'kubectl -n monitoring get pods; kubectl -n monitoring logs deploy/logs --all-containers --tail=12' ERR
bash scripts/monitoring.sh
kubectl -n argocd patch application parcelguard --type=merge -p '{"spec":{"source":{"helm":{"parameters":[{"name":"revision","value":"recovered"},{"name":"fault","value":"clean"},{"name":"monitor","value":"true"}]}}}}'
kubectl -n shipping wait --for=create podmonitor/parcelguard --timeout=150s
kubectl -n monitoring rollout status deploy/metrics-grafana --timeout=180s
kubectl -n monitoring get endpointslices -l kubernetes.io/service-name=metrics-kube-prometheus-st-prometheus
kubectl -n monitoring port-forward svc/logs 3100:3100 >/dev/null &
loki=$!
kubectl -n monitoring port-forward svc/metrics-kube-prometheus-st-prometheus 9090:9090 >/dev/null &
prom=$!
kubectl -n shipping port-forward svc/quote 8099:80 >/dev/null &
api=$!
trap 'kill "$loki" "$prom" "$api" 2>/dev/null || true' EXIT
sleep 5
for n in {1..30}; do
  curl -fsS --retry 3 --retry-connrefused -H 'Content-Type: application/json' -d '{"to":"BLR","grams":500,"service":"standard"}' http://127.0.0.1:8099/api/quote
  if curl -fsSG http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=sum(up{job="parcelguard"})' | jq -e '.data.result[0].value[1] | tonumber > 0' &&
    curl -fsSG http://127.0.0.1:3100/loki/api/v1/query_range --data-urlencode 'query={app="quote"} |= "quote"' | jq -e '.data.result|length > 0';then
    echo "Prometheus targets and Loki ingestion verified"
    exit 0
  fi
  sleep 5
done
false
