# Decisions

One line per decision: date, decision, reason.

- 2026-12-19: Conftest and Ansible run from containers (`openpolicyagent/conftest`, `ansible/Dockerfile`), nothing installed with winget. Reason: keep the host unchanged.
- 2026-12-19: Go 1.23 toolchain through `GOTOOLCHAIN=go1.23.x` with repo-local `GOMODCACHE`/`GOCACHE` under `.local/`; host has Go 1.27. Reason: spec pins Go 1.23, caches stay inside the repo for cleanup.
- 2026-12-19: Helm, Terraform plugin and Go caches pointed at `.local/` by `scripts/env.sh`. Reason: disk-stays-the-same rule.
- 2026-12-19: The user accepted the JFrog Container Registry EULA in chat and asked the agent to accept it through the API (`POST /artifactory/ui/jcr/eula/accept`) on the local and the EKS instance; `scripts/artifactory-setup.sh` does it. Reason: JCR refuses all use until the EULA is accepted.
- 2026-12-19: Artifactory runs with PostgreSQL 16 (official image) and an explicit master/join key from a gitignored secret. Reason: Artifactory 7.1xx refuses Derby, and generating its master key raced with service start on a slow node.
- 2026-12-19: Local runner image is loaded into kind (`kind load`) rather than pulled from Artifactory; a copy is still pushed to Artifactory. Reason: Docker Desktop will not push to a plain-HTTP registry, and a 2.6 GB pull per runner start overloaded the laptop node.
- 2026-12-19: EKS system nodes are t3.large, not t3.medium. Reason: on t3.medium the node running Artifactory ran out of memory and went NotReady during the first deploy; t3.large is the smallest size that holds Artifactory, Kafka, monitoring and Argo CD.
- 2026-12-19: destroy.sh deletes load balancers and k8s-elb security groups tagged for the cluster before terraform destroy. Reason: one Classic LB outlived its Service during the first destroy and blocked the subnets.
