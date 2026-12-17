#!/usr/bin/env bash
# Disposable kind test. Never points kubectl/Helm at a user's existing context.
set -euo pipefail
: "${CONTROLLER_IMAGE:?Set CONTROLLER_IMAGE to the candidate image}"
: "${WEBHOOK_IMAGE:?Set WEBHOOK_IMAGE to the candidate certgen image}"
baseline=${1:-upstream}
cluster="ingress-upgrade-$baseline-${GITHUB_RUN_ID:-$$}"
workspace=$(mktemp -d)
export KUBECONFIG="$workspace/kubeconfig"
cleanup() {
  result=$?
  if (( result != 0 )); then
    kubectl get pods,jobs,events -A || true
    kubectl -n ingress-nginx logs -l app.kubernetes.io/component=controller --tail=100 || true
  fi
  kind delete cluster --name "$cluster"
  rm -rf "$workspace"
  exit "$result"
}
trap cleanup EXIT
kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 180s
for image in "$CONTROLLER_IMAGE" "$WEBHOOK_IMAGE"; do
  docker pull "$image"
  kind load docker-image --name "$cluster" "$image"
done
case "$baseline" in
  upstream)
    helm repo add upstream https://kubernetes.github.io/ingress-nginx
    chart=(upstream/ingress-nginx --version 4.12.1)
    ;;
  fork)
    # Publication runs after this job, so the latest stable chart is the baseline.
    helm repo add pairox https://raw.githubusercontent.com/pairox/ingress-nginx/gh-pages
    chart=(pairox/ingress-nginx)
    ;;
  *) echo "Unknown baseline: $baseline" >&2; exit 1 ;;
esac
helm upgrade --install ingress-nginx "${chart[@]}" \
  --namespace ingress-nginx --create-namespace --wait --timeout 5m \
  --set controller.service.type=ClusterIP
kubectl create deployment upgrade-backend --image=registry.k8s.io/e2e-test-images/agnhost:2.53 -- /agnhost netexec --http-port=8080
kubectl expose deployment upgrade-backend --port=8080
kubectl rollout status deployment/upgrade-backend --timeout=180s
kubectl create ingress upgrade-check --class=nginx --rule='upgrade.test/*=upgrade-backend:8080'
kubectl run upgrade-client --image=curlimages/curl:8.12.1 --restart=Never --command -- sleep 1800
kubectl wait pod/upgrade-client --for=condition=Ready --timeout=180s
check() {
  kubectl exec upgrade-client -- curl --fail --silent --show-error \
    --retry 20 --retry-all-errors --retry-delay 2 -H 'Host: upgrade.test' \
    http://ingress-nginx-controller.ingress-nginx.svc.cluster.local:80/hostname
  kubectl exec upgrade-client -- curl --fail --silent --show-error --insecure --http2 \
    --retry 20 --retry-all-errors --retry-delay 2 -H 'Host: upgrade.test' \
    -o /dev/null -w '%{http_version}' \
    https://ingress-nginx-controller.ingress-nginx.svc.cluster.local:443/hostname | grep -qx '2'
}
check
kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.metadata.uid}' > "$workspace/service-uid"
helm upgrade ingress-nginx charts/ingress-nginx --namespace ingress-nginx \
  --wait --timeout 5m --set controller.service.type=ClusterIP \
  --set-string "controller.image.repository=${CONTROLLER_IMAGE%:*}" \
  --set controller.image.registry=null --set controller.image.image=null \
  --set-string "controller.image.tag=${CONTROLLER_IMAGE##*:}" --set controller.image.digest=null \
  --set-string "controller.admissionWebhooks.patch.image.repository=${WEBHOOK_IMAGE%:*}" \
  --set controller.admissionWebhooks.patch.image.registry=null --set controller.admissionWebhooks.patch.image.image=null \
  --set-string "controller.admissionWebhooks.patch.image.tag=${WEBHOOK_IMAGE##*:}" \
  --set controller.admissionWebhooks.patch.image.digest=null
check
kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.metadata.uid}' > "$workspace/service-uid-after"
cmp "$workspace/service-uid" "$workspace/service-uid-after"
kubectl -n ingress-nginx exec deployment/ingress-nginx-controller -- nginx -V
helm rollback ingress-nginx 1 --namespace ingress-nginx --wait --timeout 5m
check
echo "$baseline -> candidate: HTTP/1.1, HTTP/2, admission hooks, Service UID and rollback passed"
