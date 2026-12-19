# Decisions

One line per decision: date, decision, reason.

- 2026-12-19: Conftest and Ansible run from containers (`openpolicyagent/conftest`, `ansible/Dockerfile`), nothing installed with winget. Reason: keep the host unchanged.
- 2026-12-19: Go 1.23 toolchain through `GOTOOLCHAIN=go1.23.x` with repo-local `GOMODCACHE`/`GOCACHE` under `.local/`; host has Go 1.27. Reason: spec pins Go 1.23, caches stay inside the repo for cleanup.
- 2026-12-19: Helm, Terraform plugin and Go caches pointed at `.local/` by `scripts/env.sh`. Reason: disk-stays-the-same rule.
