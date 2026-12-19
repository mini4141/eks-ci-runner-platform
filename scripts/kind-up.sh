#!/usr/bin/env bash
# Create the local kind cluster and point every node's containerd at the in-cluster Artifactory.
. "$(dirname "$0")/env.sh"
if ! kind get clusters 2>/dev/null | grep -qx "$KIND_CLUSTER"; then
  kind create cluster --config "$ROOT/platform/kind/kind-config.yaml" --image kindest/node:v1.35.0 \
    --kubeconfig "$(winpath "$KUBECONFIG_LOCAL")"
fi
REG="artifactory.artifactory.svc.cluster.local:8082"
for node in $(kind get nodes --name "$KIND_CLUSTER"); do
  docker exec "$node" mkdir -p "/etc/containerd/certs.d/$REG"
  docker exec -i "$node" sh -c "cat > '/etc/containerd/certs.d/$REG/hosts.toml'" <<TOML
server = "http://${KIND_CLUSTER}-control-plane:30082"
[host."http://${KIND_CLUSTER}-control-plane:30082"]
  capabilities = ["pull", "resolve"]
  skip_verify = true
TOML
done
log "kind cluster $KIND_CLUSTER ready; nodes pull $REG from the Artifactory NodePort"
