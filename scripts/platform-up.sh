#!/usr/bin/env bash
# Install the platform on a cluster: Artifactory, ARC, Strimzi Kafka, monitoring, Argo CD, runner health check.
# Usage: scripts/platform-up.sh local|cloud     (KUBECONFIG is chosen from the target)
. "$(dirname "$0")/env.sh"
TARGET="${1:-local}"
cd "$ROOT"
if [ "$TARGET" = local ]; then export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"; else export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"; fi
REG_INTERNAL="artifactory.artifactory.svc.cluster.local:8082"
GH_TOKEN_VALUE="$(gh auth token)"
H() { helm upgrade --install --wait --timeout 15m "$@"; }

ns() { kubectl create namespace "$1" --dry-run=client -o yaml | kubectl apply -f - >/dev/null; }
for n in artifactory arc-systems arc-runners kafka monitoring argocd; do ns "$n"; done

# --- secrets (values from .local/ or gh at run time, never from git)
for f in artifactory-password artifactory-db-password grafana-password; do
  [ -s "$LOCAL/$f" ] || openssl rand -hex 16 | tr -d '\r\n' > "$LOCAL/$f"
done
for f in artifactory-master-key artifactory-join-key; do
  [ -s "$LOCAL/$f" ] || openssl rand -hex 32 | tr -d '\r\n' > "$LOCAL/$f"
done
AF_PW="$(cat "$LOCAL/artifactory-password")"
kubectl -n artifactory create secret generic artifactory-admin --from-literal=password="$AF_PW" \
  --from-literal=db-password="$(cat "$LOCAL/artifactory-db-password")" \
  --from-literal=master-key="$(cat "$LOCAL/artifactory-master-key")" --from-literal=join-key="$(cat "$LOCAL/artifactory-join-key")" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n arc-runners create secret generic arc-github --from-literal=github_token="$GH_TOKEN_VALUE" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n monitoring create secret generic grafana-admin --from-literal=admin-user=admin \
  --from-literal=admin-password="$(cat "$LOCAL/grafana-password")" --dry-run=client -o yaml | kubectl apply -f - >/dev/null

# --- Artifactory
log "Artifactory"
kubectl apply -f platform/artifactory/artifactory.yaml >/dev/null
kubectl -n artifactory rollout status statefulset/artifactory --timeout=20m
bash scripts/artifactory-setup.sh "$TARGET"
if [ "$TARGET" = local ]; then
  # Runner image: loaded into the kind worker for fast starts, and stored in Artifactory as a platform artifact.
  docker image inspect ecrp-runner:2.339.1 >/dev/null 2>&1 || docker build -t ecrp-runner:2.339.1 --label project=ecrp platform/arc/runner
  docker exec "$KIND_CLUSTER-worker" crictl images | grep -q ecrp-runner || kind load docker-image ecrp-runner:2.339.1 --name "$KIND_CLUSTER" --nodes "$KIND_CLUSTER-worker"
  CP=$(docker inspect -f '{{(index .NetworkSettings.Networks "kind").IPAddress}}' "$KIND_CLUSTER-control-plane")
  MSYS_NO_PATHCONV=1 docker run --rm --network kind -v /var/run/docker.sock:/var/run/docker.sock quay.io/skopeo/stable:v1.20 \
    copy -q --dest-tls-verify=false --dest-creds "admin:$AF_PW" docker-daemon:ecrp-runner:2.339.1 "docker://$CP:30082/docker-local/ecrp-runner:2.339.1"
fi

# --- Strimzi + Kafka + bridge
log "Strimzi"
H strimzi oci://quay.io/strimzi-helm/strimzi-kafka-operator --version 1.4.0 -n kafka -f platform/strimzi/operator-values.yaml
kubectl apply -f platform/strimzi/kafka.yaml >/dev/null
kubectl -n kafka wait kafka/ecrp --for=condition=Ready --timeout=15m
kubectl -n kafka rollout status deployment/ecrp-bridge --timeout=10m

# --- monitoring
log "kube-prometheus-stack"
H monitoring oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack --version 96.8.2 -n monitoring -f platform/monitoring/values.yaml
kubectl apply -f platform/monitoring/arc-monitoring.yaml >/dev/null
kubectl -n monitoring create configmap ci-runners-dashboard --from-file=platform/monitoring/dashboards/ci-runners.json \
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f - >/dev/null

# --- ARC controller and the runner scale set
log "ARC"
H arc oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set-controller --version 0.15.1 \
  -n arc-systems -f platform/arc/controller-values.yaml
RUNNER_ENV=(--from-literal=ARTIFACTORY_URL="http://$REG_INTERNAL" --from-literal=ARTIFACTORY_REGISTRY="$REG_INTERNAL"
  --from-literal=ARTIFACTORY_USER=admin --from-literal=ARTIFACTORY_PASSWORD="$AF_PW"
  --from-literal=KAFKA_BRIDGE_URL="http://ecrp-bridge-service.kafka.svc:8080" --from-literal=PLATFORM_ENV="$TARGET")
SCALE_SET_ARGS=()
if [ "$TARGET" = cloud ]; then
  OUT="$LOCAL/tf-outputs.json"
  RUNNER_IMAGE="$(python -c "import json;print(json.load(open('$(winpath "$OUT")'))['ecr_repositories']['value']['ecrp-runner'])"):2.339.1"
  ECR_SAMPLE="$(python -c "import json;print(json.load(open('$(winpath "$OUT")'))['ecr_repositories']['value']['sample-app'])")"
  BUCKET="$(python -c "import json;print(json.load(open('$(winpath "$OUT")'))['cache_bucket']['value'])")"
  ROLE="$(python -c "import json;print(json.load(open('$(winpath "$OUT")'))['runner_role_arn']['value'])")"
  RUNNER_ENV+=(--from-literal=ECR_SAMPLE_REPO="$ECR_SAMPLE" --from-literal=S3_CACHE_BUCKET="$BUCKET" --from-literal=AWS_REGION="$AWS_REGION")
  kubectl -n arc-runners create serviceaccount ci-runner --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl -n arc-runners annotate serviceaccount ci-runner --overwrite eks.amazonaws.com/role-arn="$ROLE" >/dev/null
  SCALE_SET_ARGS+=(--set template.spec.serviceAccountName=ci-runner --set "template.spec.containers[0].image=$RUNNER_IMAGE")
fi
kubectl -n arc-runners create secret generic runner-env "${RUNNER_ENV[@]}" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
H eks-ephemeral oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set --version 0.15.1 \
  -n arc-runners -f platform/arc/scale-set-values.yaml \
  --set githubConfigUrl="https://github.com/$GITHUB_OWNER/$GITHUB_REPO" "${SCALE_SET_ARGS[@]}"

# --- runner health check (Python CronJob)
kubectl -n arc-runners create configmap runner-health --from-file=runner-health/health.py --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl apply -f runner-health/cronjob.yaml >/dev/null

# --- Argo CD (app of apps; clusters are registered by scripts/argocd-clusters.sh)
log "Argo CD"
H argocd argo-cd --repo https://argoproj.github.io/argo-helm --version 10.20.12 -n argocd -f platform/argocd/values.yaml
log "platform up on $TARGET"
