#!/usr/bin/env bash
# Register both delivery targets as Argo CD cluster secrets and start the app of apps.
# Usage: scripts/argocd-clusters.sh local|cloud
. "$(dirname "$0")/env.sh"
TARGET="${1:-local}"
cd "$ROOT"
if [ "$TARGET" = local ]; then export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"; else export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"; fi
# Registry name the nodes pull from: the Artifactory NodePort on kind, the internal load balancer in AWS.
if [ "$TARGET" = local ]; then PULL_REG="${KIND_CLUSTER}-control-plane:30082"; else PULL_REG="$(cat "$LOCAL/artifactory-lb"):8082"; fi
AF_PW="$(cat "$LOCAL/artifactory-password")"

# Main cluster (kind or EKS): Argo CD's own cluster.
if [ "$TARGET" = local ]; then
  MAIN_NAME=kind; MAIN_REPO="$PULL_REG/docker-local/sample-app"; MAIN_SVC=NodePort; MAIN_PULL=artifactory-pull
  kubectl create namespace sample-app --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl -n sample-app create secret docker-registry artifactory-pull --docker-server="$PULL_REG" --docker-username=admin \
    --docker-password="$AF_PW" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
else
  MAIN_NAME=eks; MAIN_SVC=LoadBalancer; MAIN_PULL=""
  MAIN_REPO="$(python -c "import json;print(json.load(open('$(winpath "$LOCAL/tf-outputs.json")'))['ecr_repositories']['value']['sample-app'])")"
fi
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Secret
metadata:
  name: cluster-$MAIN_NAME
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: cluster
    ecrp/target: "true"
  annotations:
    ecrp/image-repository: "$MAIN_REPO"
    ecrp/service-type: "$MAIN_SVC"
    ecrp/pull-secret: "$MAIN_PULL"
type: Opaque
stringData:
  name: $MAIN_NAME
  server: https://kubernetes.default.svc
  config: '{"tlsClientConfig":{"insecure":false}}'
YAML

# k3s host: token and CA written by the Ansible k3s role.
ACCESS="$LOCAL/k3s-argocd.json"
read -r K3S_SERVER K3S_TOKEN K3S_CA < <(python -c "import json;d=json.load(open('$(winpath "$ACCESS")'));print(d['server'],d['token'],d['ca'])" | tr -d '\r')
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Secret
metadata:
  name: cluster-k3s-onprem
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: cluster
    ecrp/target: "true"
  annotations:
    ecrp/image-repository: "$PULL_REG/docker-local/sample-app"
    ecrp/service-type: NodePort
    ecrp/pull-secret: artifactory-pull
type: Opaque
stringData:
  name: k3s-onprem
  server: $K3S_SERVER
  config: '{"bearerToken":"$K3S_TOKEN","tlsClientConfig":{"caData":"$K3S_CA"}}'
YAML
kubectl apply -f platform/argocd/root-app.yaml >/dev/null
log "Argo CD: clusters $MAIN_NAME and k3s-onprem registered, root app applied"
