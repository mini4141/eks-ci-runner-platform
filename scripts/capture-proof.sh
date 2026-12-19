#!/usr/bin/env bash
# Capture proof for a phase: phase1 (local) or phase2 (cloud). Screenshots are taken headless with Playwright.
. "$(dirname "$0")/env.sh"
PHASE="${1:-phase1}"
cd "$ROOT"
R="$LOCAL/reports"
redact() { sed -E -e 's/[0-9]{12}/<account-id>/g' -e 's/(gh[opsu]_)[A-Za-z0-9]+/\1<redacted>/g' -e 's/AKIA[A-Z0-9]{16}/<access-key>/g' \
  -e "s/${OPERATOR_IP:-__none__}/<operator-ip>/g"; }
shoot() { (cd scripts/proof && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 node shoot.mjs "$1"); }
REPO="$GITHUB_OWNER/$GITHUB_REPO"

if [ "$PHASE" = phase1 ]; then
  export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"
  P=proof/phase1-local; mkdir -p $P/tests $P/logs $P/screenshots
  for t in go-test python-test terraform-test tflint conftest helm-lint ansible-check summary; do
    [ -f "$R/$t.txt" ] && redact < "$R/$t.txt" > "$P/tests/$t.txt"
  done
  B="$R/burst-local"
  { cat "$B/summary.txt"; echo; echo "== jobs (name, conclusion, started, completed)"; cat "$B/actions-jobs.tsv"; echo; echo "== recent runs"; cat "$B/actions-runs.txt"; } | redact > $P/logs/actions-runs.txt
  { echo "== runner pods sampled every 5 s (elapsed_s,runner_pods,desired_runners,run_status)"; cat "$B/scale.csv"; echo; echo "== arc-runners events"; cat "$B/pod-events.txt"; } > $P/logs/runner-pods.txt
  cp "$B/listener.log" $P/logs/arc-listener.log
  redact < "$R/conftest-blocked.txt" > $P/logs/conftest-blocked.txt
  redact < "$R/ansible-run.txt" > $P/logs/ansible-run.txt
  { echo "== terraform plan (infra/github)"; cat "$R/github-plan.txt"; echo; echo "== apply"; cat "$R/github-apply.txt"; echo; echo "== plan after apply (drift check)"; cat "$R/github-drift.txt"; } | redact > $P/logs/github-plan.txt
  git log --reverse --format='%h %ad %s' --date=iso -- platformctl > $P/logs/tdd-history.txt
  { echo "\$ k3s kubectl get nodes -o wide"; MSYS_NO_PATHCONV=1 docker exec ecrp-onprem k3s kubectl get nodes -o wide
    echo; echo "\$ k3s kubectl -n sample-app get pods,svc -o wide"; MSYS_NO_PATHCONV=1 docker exec ecrp-onprem k3s kubectl -n sample-app get pods,svc -o wide
    echo; echo "\$ curl kind (EKS stand-in) http://127.0.0.1:30080/"; curl -s http://127.0.0.1:30080/; echo
    echo "\$ curl k3s on-prem stand-in http://127.0.0.1:30081/"; curl -s http://127.0.0.1:30081/; echo
    echo; echo "\$ kubectl -n argocd get applications"; kubectl -n argocd get applications; } > $P/logs/k3s-nodes.txt
  kubectl -n kafka port-forward svc/ecrp-bridge-service 18080:8080 >/dev/null 2>&1 & PF=$!; sleep 4
  { echo "\$ kafka-console-consumer --topic build-events --from-beginning (last 25)"
    MSYS_NO_PATHCONV=1 kubectl -n kafka exec ecrp-dual-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 \
      --topic build-events --from-beginning --timeout-ms 10000 2>/dev/null | tail -25
    echo; echo "\$ platformctl stats"; KAFKA_BRIDGE_URL=http://127.0.0.1:18080 "$LOCAL/platformctl.exe" stats
    echo; echo "\$ platformctl runners status"; GITHUB_TOKEN="$(gh auth token)" "$LOCAL/platformctl.exe" runners status --owner "$GITHUB_OWNER" --repo "$GITHUB_REPO"
    echo; echo "\$ platformctl new-repo-config --repo payments-api --team payments --max-runners 4 --checks ci,lint"
    "$LOCAL/platformctl.exe" new-repo-config --repo payments-api --team payments --max-runners 4 --checks ci,lint; } > $P/logs/kafka-events.txt 2>&1
  kill $PF 2>/dev/null || true
  { echo "\$ helm list -A"; helm list -A; echo; echo "\$ kubectl get pods -A"; kubectl get pods -A; } > $P/logs/helm-status.txt
  AUTH="admin:$(cat "$LOCAL/artifactory-password")"
  { echo "\$ GET /artifactory/api/repositories"; curl -s -u "$AUTH" http://127.0.0.1:30082/artifactory/api/repositories
    echo; echo "\$ GET docker-local sample-app tags"; curl -s -u "$AUTH" http://127.0.0.1:30082/artifactory/api/docker/docker-local/v2/sample-app/tags/list
    echo; echo "\$ GET generic-local sample-app tarballs"; curl -s -u "$AUTH" "http://127.0.0.1:30082/artifactory/api/storage/generic-local/sample-app?list&deep=1"; } > $P/logs/artifactory.txt
  { echo "\$ kubectl -n arc-runners logs (runner-health CronJob, last runs)"
    for j in $(kubectl -n arc-runners get jobs -o name | grep runner-health | tail -3); do kubectl -n arc-runners logs "$j" 2>/dev/null; done; } > $P/logs/runner-health.txt
  # alerting.txt is captured while the alert fires, right after the headline burst; keep that copy.
  [ -f $P/logs/alerting.txt ] || { echo "\$ GET alertmanager /api/v2/alerts"; curl -s http://127.0.0.1:30093/api/v2/alerts
    echo; echo "\$ Prometheus rule state"; curl -s 'http://127.0.0.1:30090/api/v1/rules?type=alert'
    echo; echo "\$ kubectl -n monitoring logs deploy/oncall-webhook (pages received)"; kubectl -n monitoring logs deploy/oncall-webhook; } > $P/logs/alerting.txt
  RUN=$(cat "$B/run-id.txt"); CI_RUN=$(gh run list -R "$REPO" -w ci.yml -b main -L 1 --json databaseId -q '.[0].databaseId')
  BLOCK_RUN=$(gh run list -R "$REPO" -w infra-plan.yml -b demo/noncompliant -L 1 --json databaseId -q '.[0].databaseId')
  gh run view "$BLOCK_RUN" -R "$REPO" --log-failed 2>/dev/null | grep -E 'FAIL|tests,' | sed 's/^.*Z //' >> $P/logs/conftest-blocked.txt || true
  START=$(( $(date -d "$(head -1 "$B/actions-jobs.tsv" | cut -f3)" +%s) - 180 ))000; END=$(( $(date +%s) ))000
  cat > "$LOCAL/shots.json" <<JSON
[
 {"url":"http://127.0.0.1:30082/ui/login/","file":"../../$P/screenshots/03-artifactory.png","login":{"user":"admin","pass":"$(cat "$LOCAL/artifactory-password")"},"after":"http://127.0.0.1:30082/ui/repos/tree/General/docker-local/sample-app","delay":9000},
 {"url":"https://github.com/$REPO/actions/runs/$RUN","file":"../../$P/screenshots/01-actions-burst.png","full":true,"delay":5000},
 {"url":"http://127.0.0.1:30030/d/ci-runners/ci-runners?orgId=1&from=$START&to=$END&kiosk","file":"../../$P/screenshots/02-grafana-scale.png","delay":9000},
 {"url":"http://127.0.0.1:30443/applications?view=tree","file":"../../$P/screenshots/04-argocd.png","delay":7000},
 {"url":"https://github.com/$REPO/actions/runs/$CI_RUN","file":"../../$P/screenshots/05-ci.png","delay":5000},
 {"url":"https://github.com/$REPO/actions/runs/$BLOCK_RUN","file":"../../$P/screenshots/06-conftest-blocked.png","delay":5000},
 {"url":"http://127.0.0.1:30443/applications/argocd/sample-app-k3s-onprem?view=tree","file":"../../$P/screenshots/07-argocd-k3s-app.png","delay":7000}
]
JSON
  shoot "$(winpath "$LOCAL/shots.json")"
  rm -f "$LOCAL/shots.json"
fi
log "proof captured for $PHASE"
