# Progress

Cloud window start: 2026-12-19T09:08:58Z
Cloud window end (destroy complete): 2026-12-19T11:41:06Z (2 h 32 min: over the 2 h limit because of a network outage on the PC; destroy started as soon as the network came back)

## Disk baseline (2026-12-19T05:50Z)

- Free on C: 43.06 GB
- `docker system df`: 3 images 2.842 GB, 3 containers, 10 local volumes 688.5 MB, build cache 0 B
- Containers: roblox-trend-analytics-postgres-1, casebook-embeddings, casebook-vector-db (not ours)
- Networks: bridge, casebook_default, host, kind, none, roblox-trend-analytics_default (`kind` network pre-exists, kept)
- Volumes: 10 (8 anonymous + casebook_novelty-models, casebook_novelty-postgres, roblox-trend-analytics_radar_postgres)
- Images: pgvector/pgvector:pg17, alpine/ollama:0.33.2, timescale/timescaledb
- kind clusters: none
- Host caches: go-build 392 MB (this project uses repo-local Go/Helm/Terraform caches)

## Phase 0: scaffold

- [x] Layout, README, PROGRESS, DECISIONS, .gitignore, .gitattributes, .env.example, CI workflow

## Coverage matrix (SPECS §2)

- [x] GitHub administration as code
- [x] GitHub Actions with self-hosted runners
- [x] Runners on Kubernetes (EKS) with ARC
- [x] Linux administration and hardening
- [x] AWS EC2, EKS, IAM, VPC
- [x] Terraform at scale
- [x] Artifactory or artifact management
- [x] Docker and Kubernetes
- [x] Reusable Terraform modules consumed by others
- [x] CI guardrails: policy checks, approval gates
- [x] Kubernetes with Helm and Argo
- [x] Self-managed cluster on-prem
- [x] Kafka on Kubernetes
- [x] Python or Go with TDD
- [x] On-call and incident response
- [x] Observability

## Phase 1: local (SPECS §9)

- [x] tests/: go-test, terraform-test, conftest, ansible-check
- [x] logs/: actions-runs, runner-pods, conftest-blocked, kafka-events, k3s-nodes, tdd-history
- [x] screenshots/01-actions-burst.png, 02-grafana-scale.png, 03-artifactory.png, 04-argocd.png, 05-ci.png
- [x] `scripts/test-all.sh` green, CI on main green

Phase 1 done 2026-12-19: test-all 7/7 layers + headline (20 jobs, pods 0 -> 6 -> 0 in 530 s), alert fired, release v1.0.1 on both clusters.

## Phase 2: cloud (SPECS §10)

- [x] screenshots/01-cloud-actions-burst.png (plus 02-cloud-build-irsa.png)
- [ ] 02-cloud-grafana-scale.png, 03-cloud-argocd.png: MISSING (network outage on the PC during capture; window limit reached; destroyed first)
- [x] logs/cloud-runner-pods.txt, resources.txt, tests/cloud-burst.txt (20/20, pods 0 -> 6 -> 0 in 473 s), tests/cloud-smoke.txt (EKS and k3s both v1.0.1)

Phase 2 notes: the first deploy put Artifactory on t3.medium system nodes; one node ran out of memory and went NotReady, so the system nodes became t3.large (replacing the node group took about 15 minutes). An interrupted Helm install of monitoring had to be removed and re-run. A network outage on the PC (DNS failing for EKS and GitHub) stopped the session from about 10:34 to 11:21 UTC; by then the window had passed 2 hours, so destroy started at once at 11:22 and the Grafana and Argo CD cloud screenshots were not taken.

## Phase 3: destroy (SPECS §11)

- [x] destroy.sh run (44 resources destroyed, re-run destroys 0), verify-destroyed.sh exit 0, no self-hosted runner left on GitHub
- Note: one Classic Load Balancer created by the cloud controller for `sample-app` outlived its Service and blocked the subnets; it and its `k8s-elb-*` security group were deleted by hand (both tagged `kubernetes.io/cluster/eks-ci-runner-platform=owned`). `destroy.sh` now does this itself.

## Phase 4: write-up

- [x] docs/PORTFOLIO.md, README.md, proof/README.md

## Disk check (2026-12-19)

- Removed: kind cluster, on-prem container and volume, 6 project images (runner, Ansible, on-prem, kindest/node, conftest, skopeo), 3.3 GB build cache, repo `.local/` (Go, Helm, Terraform, npm caches, kubeconfigs, generated passwords), `.terraform/`, plans, destroyed-stack state, `node_modules`, Playwright temp profiles. Docker back to baseline (3 images, 10 volumes, 0 B cache).
- Kept: `infra/github/terraform.tfstate` (tracks the live ruleset and `prod` environment on GitHub).
- Compaction (user said yes): fstrim 8.2 GiB, Docker stopped, `wsl --shutdown`, diskpart compact: `docker_data.vhdx` 28.80 GB -> 7.58 GB. Docker restarted, other projects' 3 containers healthy.
- Free 46.19 GB vs baseline 43.06 GB (kept source + proof 3.7 MB): PASS.
