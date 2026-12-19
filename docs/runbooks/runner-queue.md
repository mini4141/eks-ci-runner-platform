# Runbook: RunnerQueueTimeHigh

**Alert:** p95 time between a job being assigned to the `eks-ephemeral` scale set and the job starting on a runner is above 2 minutes for 1 minute.
**Severity:** page (team `ci-platform`). **Dashboard:** Grafana "CI runners: scale, queue time, job duration".

## What it means

Developers are waiting for CI. Either the scale set is at its ceiling (`maxRunners`), new runner pods cannot be scheduled, or runners start but fail to register.

## Triage (5 minutes)

1. Scale curve panel: is `desired` at the maximum (6)? Then demand is above capacity: go to "At the ceiling".
2. `kubectl -n arc-runners get pods`: runner pods `Pending`? Go to "Pods cannot schedule".
3. `platformctl runners status`: runners `offline` or many registered but idle? Go to "Runners do not register".
4. `kubectl -n arc-systems logs -l app.kubernetes.io/component=runner-scale-set-listener --tail=100` for GitHub API errors (401 means the token in `arc-runners/arc-github` expired).

## Fixes

- **At the ceiling:** a temporary burst is fine; the alert resolves when the queue drains. If it repeats daily, raise `maxRunners` in `platform/arc/scale-set-values.yaml` and `max_size` of the `runner-pool` module together (`platformctl new-repo-config` renders the inputs), plan, pass Conftest, get `prod` approval, apply.
- **Pods cannot schedule:** `kubectl describe pod` on a pending runner. `Insufficient cpu/memory` with the node group at its max: same as above. Node group at 0 and not growing: check cluster-autoscaler logs (`kubectl -n kube-system logs deploy/cluster-autoscaler-aws-cluster-autoscaler`) for IAM or ASG tag errors.
- **Runners do not register:** rotate the token: `scripts/platform-up.sh cloud` re-creates `arc-github` from `gh auth token`; then delete the listener pod so it restarts.
- **Image pulls slow:** runner image comes from ECR (cloud) or Artifactory (local); check `kubectl get events -n arc-runners` for `Pulling` taking minutes.

## After the incident

Post the timeline (alert fired, cause, fix, resolved) in the on-call channel, and add a line to this runbook if the cause was new.
