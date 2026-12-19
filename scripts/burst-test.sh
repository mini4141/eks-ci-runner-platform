#!/usr/bin/env bash
# Headline test: dispatch N burst jobs, sample runner pods every 5 s, pass when pods go 0 -> (1..6) -> 0 within 10 minutes
# and every job succeeded. Usage: scripts/burst-test.sh local|cloud [N]
. "$(dirname "$0")/env.sh"
TARGET="${1:-local}"; N="${2:-20}"; WORK="${WORK_SECONDS:-60}"
if [ "$TARGET" = local ]; then export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"; else export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"; fi
OUT="$ROOT/.local/reports/burst-$TARGET"; mkdir -p "$OUT"
REPO="$GITHUB_OWNER/$GITHUB_REPO"
pods() { kubectl -n arc-runners get pods --no-headers 2>/dev/null | grep -c 'eks-ephemeral-.*-runner-' || true; }

before="$(pods)"
log "runner pods before: $before"
[ "$before" = 0 ] || { echo "scale set is not idle ($before pods)"; exit 1; }
start=$(date -u +%s)
gh workflow run burst.yml -R "$REPO" -f jobs="$N" -f work_seconds="$WORK"
sleep 8
RUN_ID=$(gh run list -R "$REPO" -w burst.yml -L 1 --json databaseId -q '.[0].databaseId')
echo "$RUN_ID" > "$OUT/run-id.txt"
log "run $RUN_ID dispatched"
echo "elapsed_s,runner_pods,desired_runners,run_status" > "$OUT/scale.csv"
max=0; done_at=""
while :; do
  now=$(date -u +%s); el=$((now - start))
  p=$(pods)
  desired=$(kubectl -n arc-runners get autoscalingrunnerset eks-ephemeral -o jsonpath='{.status.currentRunners}' 2>/dev/null || echo "")
  st=$(gh run view "$RUN_ID" -R "$REPO" --json status -q .status 2>/dev/null || echo unknown)
  echo "$el,$p,${desired:-0},$st" >> "$OUT/scale.csv"
  [ "$p" -gt "$max" ] && max=$p
  if [ "$st" = completed ] && [ "$p" = 0 ]; then done_at=$el; break; fi
  [ "$el" -gt 1200 ] && break
  sleep 5
done
gh run view "$RUN_ID" -R "$REPO" --json jobs -q '.jobs[] | [.name, .conclusion, .startedAt, .completedAt] | @tsv' > "$OUT/actions-jobs.tsv"
gh run list -R "$REPO" -L 10 > "$OUT/actions-runs.txt"
kubectl -n arc-runners get events --sort-by=.lastTimestamp > "$OUT/pod-events.txt" 2>&1 || true
kubectl -n arc-systems logs -l app.kubernetes.io/component=runner-scale-set-listener --tail=400 > "$OUT/listener.log" 2>&1 || true
ok_jobs=$(grep -c $'\tsuccess\t' "$OUT/actions-jobs.tsv" || true)
{
  echo "run: https://github.com/$REPO/actions/runs/$RUN_ID"
  echo "jobs requested: $N, burst jobs succeeded: $(grep -c '^burst' "$OUT/actions-jobs.tsv" | xargs -I{} echo {}) listed, $ok_jobs success"
  echo "runner pods: before 0, max $max, after 0 at ${done_at:-never} s after dispatch"
} | tee "$OUT/summary.txt"
[ -n "$done_at" ] && [ "$done_at" -le 600 ] && [ "$max" -ge 1 ] && [ "$max" -le 6 ] && [ "$ok_jobs" -ge "$N" ]
