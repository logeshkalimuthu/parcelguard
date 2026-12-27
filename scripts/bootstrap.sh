#!/usr/bin/env bash
set -euo pipefail
# Install controllers only into an explicitly chosen, dedicated cluster.
: "${TARGET_CONTEXT:?Set TARGET_CONTEXT to the dedicated cluster context}"
test "$(kubectl config current-context)" = "$TARGET_CONTEXT"
kubectl apply -f deploy/namespace.yaml
for ns in argo-rollouts argocd; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done
kubectl apply --server-side -n argo-rollouts -f https://github.com/argoproj/argo-rollouts/releases/download/v1.11.0/install.yaml
kubectl apply --server-side -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/core-install.yaml
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml
if [[ "$TARGET_CONTEXT" == kind-parcelguard ]]; then
  # Disposable kind nodes use self-signed kubelet certificates.
  kubectl -n kube-system patch deployment metrics-server --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi
kubectl -n argo-rollouts rollout status deploy/argo-rollouts --timeout=180s
kubectl -n argocd rollout status sts/argocd-application-controller --timeout=240s
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=180s
kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s
