#!/usr/bin/env bash
# GitOps release: build VERSION on the runners, then bump deploy/sample-app/values.yaml; Argo CD rolls it out to both clusters.
. "$(dirname "$0")/env.sh"
VERSION="$1"; [ -n "$VERSION" ] || { echo "usage: $0 vX.Y.Z"; exit 1; }
cd "$ROOT"
gh workflow run build.yml -R "$GITHUB_OWNER/$GITHUB_REPO" -f version="$VERSION"
sleep 10
RUN=$(gh run list -R "$GITHUB_OWNER/$GITHUB_REPO" -w build.yml -L 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN" -R "$GITHUB_OWNER/$GITHUB_REPO" --exit-status >/dev/null
sed -i "s/^  tag: .*/  tag: $VERSION/" deploy/sample-app/values.yaml
git add deploy/sample-app/values.yaml
git commit -qm "release: sample-app $VERSION

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git push -q origin main
log "release $VERSION pushed; Argo CD syncs both clusters within its reconciliation interval"
