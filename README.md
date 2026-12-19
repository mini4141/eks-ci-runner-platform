# eks-ci-runner-platform

[![ci](https://github.com/mini4141/eks-ci-runner-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/eks-ci-runner-platform/actions/workflows/ci.yml)

A self-service CI/CD platform: GitHub Actions jobs run on **ephemeral self-hosted runners** that Actions Runner Controller scales from zero on EKS; builds publish images and tarballs to **Artifactory** (JFrog Container Registry); infrastructure and this repository's GitHub settings live in **tested Terraform modules** gated by **Conftest** policies and a `prod` approval; **Argo CD** delivers one app to EKS and to an **on-prem k3s** host that **Ansible** installs and hardens. Build events flow through **Kafka** (Strimzi) to `platformctl`, a Go CLI; **Prometheus/Grafana/Alertmanager** watch queue time and scaling.

Headline: 20 dispatched jobs scale runner pods 0 -> 6 -> 0 within 10 minutes, and a non-compliant Terraform plan is blocked.

```mermaid
flowchart LR
  GH[GitHub repo<br/>ruleset + prod env as code] -->|jobs| ARC[ARC controller + listener]
  ARC --> RP[ephemeral runner pods<br/>non-root, own node group]
  RP -->|ko push, tarball| AF[Artifactory JCR]
  RP -->|crane copy| ECR[(ECR mirror)]
  RP -->|build events| BR[Strimzi bridge] --> K[(Kafka build-events)]
  K --> CLI[platformctl stats]
  AC[Argo CD<br/>app of apps + ApplicationSet] -->|sync| EKS[sample-app on EKS]
  AC -->|sync| K3S[sample-app on k3s host]
  AN[Ansible over SSM] --> K3S
  ECR --> EKS
  AF --> K3S
  TF[Terraform modules<br/>vpc, eks, runner-pool, k3s-host] -->|plan JSON| CT{Conftest}
  CT -->|pass + prod approval| AWS[(AWS)]
  ARC & RP --> PR[Prometheus] --> GF[Grafana]
  PR --> AM[Alertmanager] --> OC[on-call webhook + runbook]
```

## Layout

| Path | What |
|---|---|
| `infra/modules/{vpc,eks,runner-pool,k3s-host}` | Reusable modules with `terraform test` (mock provider) and tflint; see [docs/modules.md](docs/modules.md) |
| `infra/live` | AWS showcase composing the modules, ECR, S3 build cache, IRSA roles |
| `infra/github` | This repository's ruleset, `prod` environment with a required reviewer, Actions variables |
| `infra/examples/guardrail-demo` | A team change planned offline in CI and gated by Conftest |
| `policies/` | Rego policies (Terraform plans, Kubernetes manifests) with pass and fail fixtures |
| `platform/` | Values and manifests: ARC, Artifactory, Strimzi, monitoring, Argo CD, kind |
| `ansible/` | Roles `hardening`, `patch`, `k3s`; control-node image; local on-prem stand-in |
| `platformctl/` | Go CLI: `runners status`, `stats`, `new-repo-config` (built test-first) |
| `runner-health/` | Python 3.12 health check run as a CronJob |
| `sample-app/` | Tiny Go service and its Helm chart; `deploy/sample-app/values.yaml` is the release |
| `.github/workflows` | `ci` (cloud-free tests), `burst` and `build` (self-hosted), `infra-plan` (Conftest + approval gate) |

## Quickstart (local, no cloud calls)

Needs Docker Desktop, kind, kubectl, Helm, Terraform, tflint, Go, Python, `gh` (logged in). Conftest and Ansible run in containers.

```bash
scripts/dev-up.sh          # kind + on-prem k3s stand-in + platform + Argo CD targets + demo build
scripts/test-all.sh        # every test layer incl. the 20-job headline burst
scripts/guardrail-demo.sh  # blocked plan, then the fixed plan
scripts/release.sh v1.0.2  # build on the runners, bump the release, Argo CD rolls out to both clusters
scripts/capture-proof.sh phase1
scripts/dev-down.sh
```

Local endpoints: sample-app kind `:30080`, k3s `:30081`, Artifactory `:30082`, Grafana `:30030`, Argo CD `:30443`, Prometheus `:30090`, Alertmanager `:30093` (all on 127.0.0.1).

## Deploy and destroy (AWS, profile `deployer`, ap-southeast-2)

```bash
scripts/deploy.sh             # plan -> Conftest -> apply, platform on EKS, Ansible over SSM, Argo CD, seed build
scripts/burst-test.sh cloud 20
scripts/capture-proof.sh phase2
scripts/destroy.sh            # deregisters runners, deletes LBs and apps, empties S3, terraform destroy
scripts/verify-destroyed.sh   # exit 0 only when nothing billable remains
```

GitHub Actions never holds cloud credentials: it builds and tests only. The GitHub token for ARC comes from `gh auth token` at deploy time into a Kubernetes secret.

## Proof and write-up

- [proof/README.md](proof/README.md): every artifact with what it proves.
- [docs/PORTFOLIO.md](docs/PORTFOLIO.md): problem, architecture, stack-to-requirement table, what was hard, cost.
- [docs/DECISIONS.md](docs/DECISIONS.md), [docs/runbooks/runner-queue.md](docs/runbooks/runner-queue.md), [docs/AI_USAGE.md](docs/AI_USAGE.md).
