#!/usr/bin/env bash
set -euo pipefail
# This is a disposable test cluster only. Never inject faults on EKS.
export TARGET_CONTEXT=kind-parcelguard
[[ "$(kubectl config current-context)" == "$TARGET_CONTEXT" ]]
k(){ kubectl -n shipping "$@"; }
app(){ kubectl -n argocd "$@"; }
diagnose(){
  app get application parcelguard -o yaml || true
  k get pods,rs,svc,hpa,job,analysisrun -o wide || true
  k get rollout quote -o yaml || true
  k get events --sort-by='.lastTimestamp' | tail -40 || true
  k logs -l app=tariff-check --tail=6 --max-log-requests=15 || true
}
trap 'diagnose' ERR
bash scripts/bootstrap.sh
commit="${GITHUB_SHA:-$(git rev-parse HEAD)}"
sed "s/targetRevision: main/targetRevision: $commit/" deploy/gitops/application.yaml | kubectl apply -f -
app wait --for=jsonpath='{.status.sync.status}'=Synced application/parcelguard --timeout=240s
k wait --for=jsonpath='{.status.phase}'=Healthy rollout/quote --timeout=180s
echo "GitOps sync and initial rollout passed"
# Keep GitOps on, patch its Helm parameters in the isolated Application.
change(){
  app patch application parcelguard --type=merge -p "{\"spec\":{\"source\":{\"helm\":{\"parameters\":[{\"name\":\"revision\",\"value\":\"$1\"},{\"name\":\"fault\",\"value\":\"$2\"}]}}}}"
  k wait --for=jsonpath='{.spec.template.metadata.annotations.parcelguard\.io/revision}'="$1" rollout/quote --timeout=180s
}
hash(){ k get service "$1" -o jsonpath='{.spec.selector.rollouts-pod-template-hash}'; }
old=$(hash quote)
test -n "$old"
change green clean
for i in {1..90}; do
  if [[ "$(k get rollout quote -o jsonpath='{.status.phase}')" == Degraded ]]; then false; fi
  if [[ "$(hash quote)" != "$old" && "$(k get rollout quote -o jsonpath='{.status.phase}')" == Healthy ]];then break;fi
  sleep 2
done
good=$(hash quote)
[[ -n "$good" && "$good" != "$old" ]]
k wait --for=jsonpath='{.status.phase}'=Healthy rollout/quote --timeout=120s
echo "Promotion passed: $old -> $good"
change bad-price heavy
k wait --for=jsonpath='{.status.phase}'=Degraded rollout/quote --timeout=240s
[[ "$(hash quote)" == "$good" ]]
k get analysisrun -o json | jq -e 'any(.items[]; .status.phase=="Failed" and (.spec.args | any(.name=="phase" and .value=="active")))'
echo "Bad release rolled back to $good"
change recovered clean
sleep 5
k wait --for=jsonpath='{.status.phase}'=Healthy rollout/quote --timeout=240s
selector="rollouts-pod-template-hash=$(hash quote)"
victim=$(k get pods -l "$selector" -o name | head -1)
k delete "$victim" --timeout=60s
k wait --for=condition=Ready pod -l "$selector" --timeout=120s
k get pods -l "$selector" -o json | jq -e '[.items[] | select(.status.containerStatuses[0].ready==true)] | length>=2'
echo "Replacement passed"
# Run across the Service, inside kind, so all replicas receive load.
k apply -f deploy/load.yaml
k wait --for=condition=Ready pod -l app=quote-load --timeout=90s
for i in {1..50};do
  k get hpa
  if (( $(k get rollout quote -o jsonpath='{.spec.replicas}') > 2 )); then break; fi
  sleep 3
done
test "$(k get rollout quote -o jsonpath='{.spec.replicas}')" -gt 2
k wait --for=condition=complete job/quote-load --timeout=200s
k logs job/quote-load
echo "Autoscaling and HTTP availability passed"
k get analysisrun,rollout,svc,hpa
