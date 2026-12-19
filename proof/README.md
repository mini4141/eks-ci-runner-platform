# Proof index

Every artifact on one line, with what it proves. Captured by `scripts/capture-proof.sh <phase>` (screenshots: Playwright headless).

## Phase 1: local (kind as the EKS stand-in, an Ubuntu container as the on-prem k3s host)

### Tests
- [tests/summary.txt](phase1-local/tests/summary.txt): every local layer of `scripts/test-all.sh` PASS, plus the headline burst.
- [tests/go-test.txt](phase1-local/tests/go-test.txt): `platformctl` (runners status, stats, new-repo-config) and sample-app Go tests.
- [tests/python-test.txt](phase1-local/tests/python-test.txt): runner health check (Python 3.12) unit tests.
- [tests/terraform-test.txt](phase1-local/tests/terraform-test.txt): `terraform test` for the vpc, eks, runner-pool and k3s-host modules (mock provider, 8 runs).
- [tests/tflint.txt](phase1-local/tests/tflint.txt): tflint on every module and root.
- [tests/conftest.txt](phase1-local/tests/conftest.txt): one pass and one fail fixture per policy, the demo plan, and rendered manifests (sample-app chart, ARC runner scale set, platform manifests).
- [tests/helm-lint.txt](phase1-local/tests/helm-lint.txt): sample-app chart lint.
- [tests/ansible-check.txt](phase1-local/tests/ansible-check.txt): Ansible check mode against the on-prem container.

### Logs
- [logs/actions-runs.txt](phase1-local/logs/actions-runs.txt): headline: 20 burst jobs all `success` on self-hosted ephemeral runners; summary line "pods 0 -> max 6 -> 0 at 530 s".
- [logs/runner-pods.txt](phase1-local/logs/runner-pods.txt): runner pod count sampled every 5 s during the burst, and the arc-runners pod events.
- [logs/arc-listener.log](phase1-local/logs/arc-listener.log): ARC listener scaling decisions.
- [logs/conftest-blocked.txt](phase1-local/logs/conftest-blocked.txt): the non-compliant plan blocked (untagged bucket, public bucket, SSH open to 0.0.0.0/0), the fixed plan passing, and the same block in GitHub Actions.
- [logs/github-plan.txt](phase1-local/logs/github-plan.txt): Terraform GitHub provider: ruleset, `prod` environment with a required reviewer, Actions variables; second plan shows no drift.
- [logs/ansible-run.txt](phase1-local/logs/ansible-run.txt): Ansible hardening, patch and k3s roles applied to a fresh Ubuntu host.
- [logs/k3s-nodes.txt](phase1-local/logs/k3s-nodes.txt): k3s node Ready, sample-app running there, both clusters answering the same version (v1.0.1) after a GitOps release.
- [logs/kafka-events.txt](phase1-local/logs/kafka-events.txt): build events on the Strimzi Kafka topic, `platformctl stats`, `runners status` and `new-repo-config` output.
- [logs/artifactory.txt](phase1-local/logs/artifactory.txt): Artifactory repositories, sample-app image tags and generic tarballs built by the runners.
- [logs/alerting.txt](phase1-local/logs/alerting.txt): `RunnerQueueTimeHigh` firing (p95 queue time 138 s) and the page received by the on-call webhook with the runbook link.
- [logs/runner-health.txt](phase1-local/logs/runner-health.txt): Python runner health CronJob output.
- [logs/helm-status.txt](phase1-local/logs/helm-status.txt): Helm releases and every pod on the cluster.
- [logs/tdd-history.txt](phase1-local/logs/tdd-history.txt): `platformctl` commit history: failing test committed before the code for runners status, stats and new-repo-config.

### Screenshots
- [01-actions-burst.png](phase1-local/screenshots/01-actions-burst.png): the 20-job burst run on GitHub Actions, all green.
- [02-grafana-scale.png](phase1-local/screenshots/02-grafana-scale.png): Grafana runner scale curve (0 -> 6 -> 0), queue time p50/p95, job duration, jobs completed.
- [03-artifactory.png](phase1-local/screenshots/03-artifactory.png): JFrog Container Registry with docker-local (ecrp-runner, sample-app) and generic-local.
- [04-argocd.png](phase1-local/screenshots/04-argocd.png): Argo CD app of apps and one ApplicationSet with two clusters (kind and k3s-onprem), all Synced and Healthy.
- [05-ci.png](phase1-local/screenshots/05-ci.png): CI on main green.
- [06-conftest-blocked.png](phase1-local/screenshots/06-conftest-blocked.png): infra-plan on the `demo/noncompliant` branch failing at the Conftest gate.
- [07-argocd-k3s-app.png](phase1-local/screenshots/07-argocd-k3s-app.png): the sample app resource tree on the k3s cluster.
- [08-alertmanager-firing.png](phase1-local/screenshots/08-alertmanager-firing.png): Alertmanager with the runner queue alert firing.
