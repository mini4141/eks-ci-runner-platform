#!/usr/bin/env bash
# Demo data: make sure the release in deploy/sample-app/values.yaml exists in Artifactory (build it on the runners if not).
. "$(dirname "$0")/env.sh"
TARGET="${1:-local}"
VERSION="$(sed -n 's/^  tag: //p' "$ROOT/deploy/sample-app/values.yaml")"
AUTH="admin:$(cat "$LOCAL/artifactory-password")"
if [ "$TARGET" = local ]; then AF=http://127.0.0.1:30082; else
  export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"
  kubectl -n artifactory port-forward svc/artifactory 18082:8082 >/dev/null 2>&1 & PF=$!; trap 'kill $PF 2>/dev/null' EXIT; sleep 3
  AF=http://127.0.0.1:18082
fi
if curl -fsS -u "$AUTH" "$AF/artifactory/api/docker/docker-local/v2/sample-app/tags/list" 2>/dev/null | grep -q "\"$VERSION\""; then
  log "sample-app $VERSION already in Artifactory"; exit 0
fi
log "building sample-app $VERSION on the ephemeral runners"
gh workflow run build.yml -R "$GITHUB_OWNER/$GITHUB_REPO" -f version="$VERSION"
sleep 10
RUN=$(gh run list -R "$GITHUB_OWNER/$GITHUB_REPO" -w build.yml -L 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN" -R "$GITHUB_OWNER/$GITHUB_REPO" --exit-status >/dev/null
log "build $RUN done"
