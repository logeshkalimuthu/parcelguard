#!/usr/bin/env bash
set -euo pipefail
# Install controllers only into an explicitly chosen, dedicated cluster.
: "${TARGET_CONTEXT:?Set TARGET_CONTEXT to the dedicated cluster context}"
test "$(kubectl config current-context)" = "$TARGET_CONTEXT"
kubectl apply -f deploy/namespace.yaml
for ns in argo-rollouts argocd; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done
manifest=$(mktemp)
trap 'rm -f "$manifest"' EXIT
install_manifest(){
  local url="$1" digest="$2"
  shift 2
  curl -fsSL --retry 5 --retry-delay 3 --connect-timeout 15 --max-time 120 "$url" -o "$manifest"
  echo "$digest  $manifest" | sha256sum --check -
  kubectl apply "$@" -f "$manifest"
}
install_manifest https://github.com/argoproj/argo-rollouts/releases/download/v1.11.0/install.yaml \
  8ba1b15e22b4d1a38b12893af295fa803a925ac456aac8dda97f7149fdddcffc --server-side -n argo-rollouts
install_manifest https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/core-install.yaml \
  4ef58c3726ada9932de025ac6891cf473e2aefacfbf4d70b63a44f287947094f --server-side -n argocd
install_manifest https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml \
  2c8b89d78dadd8e0b73c8d00a684d5e5e067f622616ef0f6af9b0278638cf504
if [[ "$TARGET_CONTEXT" == kind-parcelguard ]]; then
  # Disposable kind nodes use self-signed kubelet certificates.
  kubectl -n kube-system patch deployment metrics-server --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi
kubectl -n argo-rollouts rollout status deploy/argo-rollouts --timeout=180s
kubectl -n argocd rollout status sts/argocd-application-controller --timeout=240s
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=180s
kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s
