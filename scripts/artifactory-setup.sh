#!/usr/bin/env bash
# Make sure the docker-local and generic-local repositories exist and push the platform runner image.
# Usage: scripts/artifactory-setup.sh local|cloud
. "$(dirname "$0")/env.sh"
TARGET="${1:-local}"
if [ "$TARGET" = local ]; then export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"; else export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"; fi
AUTH="admin:$(cat "$LOCAL/artifactory-password")"
PF_PID=""
if [ "$TARGET" = local ]; then
  AF=http://127.0.0.1:30082
else
  kubectl -n artifactory port-forward svc/artifactory 18082:8082 >/dev/null 2>&1 & PF_PID=$!
  trap '[ -n "$PF_PID" ] && kill $PF_PID 2>/dev/null' EXIT
  AF=http://127.0.0.1:18082
fi
for i in $(seq 1 60); do curl -fsS "$AF/router/api/v1/system/readiness" >/dev/null 2>&1 && break; sleep 5; done
# JCR refuses all use until its EULA is accepted. The user accepted it and asked for this call (docs/DECISIONS.md).
curl -fsS -o /dev/null -u "$AUTH" -X POST -H 'X-Requested-With: XMLHttpRequest' "$AF/artifactory/ui/jcr/eula/accept"
repos="$(curl -fsS -u "$AUTH" "$AF/artifactory/api/repositories")"
for spec in "docker-local docker" "generic-local generic"; do
  set -- $spec
  if ! grep -q "\"key\" *: *\"$1\"" <<<"$repos"; then
    log "creating $1"
    curl -fsS -u "$AUTH" -X PATCH "$AF/artifactory/api/system/configuration" -H 'Content-Type: application/yaml' --data-binary @- <<YAML
localRepositories:
  $1:
    type: $2
$( [ "$2" = docker ] && printf '    dockerApiVersion: V2\n' )
YAML
    echo
  fi
done
curl -fsS -u "$AUTH" "$AF/artifactory/api/repositories" | tr -d '\n' ; echo
