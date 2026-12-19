# Progress

Cloud window start: 2026-12-19T09:08:58Z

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

- [ ] GitHub administration as code
- [ ] GitHub Actions with self-hosted runners
- [ ] Runners on Kubernetes (EKS) with ARC
- [ ] Linux administration and hardening
- [ ] AWS EC2, EKS, IAM, VPC
- [ ] Terraform at scale
- [ ] Artifactory or artifact management
- [ ] Docker and Kubernetes
- [ ] Reusable Terraform modules consumed by others
- [ ] CI guardrails: policy checks, approval gates
- [ ] Kubernetes with Helm and Argo
- [ ] Self-managed cluster on-prem
- [ ] Kafka on Kubernetes
- [ ] Python or Go with TDD
- [ ] On-call and incident response
- [ ] Observability

## Phase 1: local (SPECS §9)

- [x] tests/: go-test, terraform-test, conftest, ansible-check
- [x] logs/: actions-runs, runner-pods, conftest-blocked, kafka-events, k3s-nodes, tdd-history
- [x] screenshots/01-actions-burst.png, 02-grafana-scale.png, 03-artifactory.png, 04-argocd.png, 05-ci.png
- [x] `scripts/test-all.sh` green, CI on main green

Phase 1 done 2026-12-19: test-all 7/7 layers + headline (20 jobs, pods 0 -> 6 -> 0 in 530 s), alert fired, release v1.0.1 on both clusters.

## Phase 2: cloud (SPECS §10)

- [ ] screenshots/01-cloud-actions-burst.png, 02-cloud-grafana-scale.png, 03-cloud-argocd.png
- [ ] logs/cloud-runner-pods.txt, resources.txt

## Phase 3: destroy (SPECS §11)

- [ ] destroy.sh run, verify-destroyed.sh exit 0, no self-hosted runner left on GitHub

## Phase 4: write-up

- [ ] docs/PORTFOLIO.md, README.md, proof/README.md
