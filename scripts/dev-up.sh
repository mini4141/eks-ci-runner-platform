#!/usr/bin/env bash
# Start everything locally: kind (EKS stand-in), the on-prem k3s stand-in, the platform, Argo CD targets and demo data.
. "$(dirname "$0")/env.sh"
cd "$ROOT"
bash scripts/kind-up.sh
bash scripts/onprem-up.sh
bash scripts/platform-up.sh local
printf 'k3s_registry_password: "%s"\n' "$(cat "$LOCAL/artifactory-password")" > "$LOCAL/ansible-secrets.yml"
bash scripts/ansible.sh inventories/local.yml site.yml -e @/local/ansible-secrets.yml
bash scripts/argocd-clusters.sh local
bash scripts/seed.sh local
log "local platform up: sample-app kind http://127.0.0.1:30080  k3s http://127.0.0.1:30081  Grafana http://127.0.0.1:30030  Argo CD http://127.0.0.1:30443  Artifactory http://127.0.0.1:30082"
