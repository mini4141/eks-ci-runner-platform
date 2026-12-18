# SPECS.md: EKS CI Runner Platform

## 1. Summary

An internal CI/CD platform for an engineering organisation. GitHub Actions jobs from this repository run on **ephemeral self-hosted runners** that Actions Runner Controller scales on EKS. Builds push images and artifacts to **Artifactory**. All infrastructure, and this repository's GitHub settings, live in **tested Terraform modules**; every plan passes **Conftest** policies and an approval gate before apply. **Argo CD** delivers a sample app to EKS and to an **on-prem k3s** host installed by Ansible. Build events flow through Kafka to `platformctl`, a Go self-service CLI, and Grafana shows queue time and scaling.

**Demo story:**
1. Show the runner scale set at 0 runners.
2. Dispatch 20 jobs; runners scale up, jobs run, runners scale back to 0.
3. A build pushes an image to Artifactory; Argo CD rolls it out to EKS and k3s.
4. Open a branch with a non-compliant Terraform change; Conftest blocks it.
5. `platformctl runners status` and `platformctl stats` print live data.
6. Grafana shows queue time, job duration and the scale curve.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| GitHub administration as code | `infra/github/` (rulesets, environments) | `logs/github-plan.txt` |
| GitHub Actions with self-hosted runners | `.github/workflows/burst.yml` | `logs/actions-runs.txt` |
| Runners on Kubernetes (EKS) with ARC | `platform/arc/` | `logs/runner-pods.txt` |
| Linux administration and hardening | `ansible/roles/hardening` | `logs/ansible-run.txt` |
| AWS EC2, EKS, IAM, VPC | `infra/modules/*` | `phase2-cloud/resources.txt` |
| Terraform at scale | modules with tests | `tests/terraform-test.txt` |
| Artifactory or artifact management | Artifactory (JCR) | `screenshots/03-artifactory.png` |
| Docker and Kubernetes | images, Helm | `logs/helm-status.txt` |
| Reusable Terraform modules consumed by others | `infra/modules`, examples | `docs/modules.md` |
| CI guardrails: policy checks, approval gates | Conftest, environments | `logs/conftest-blocked.txt` |
| Kubernetes with Helm and Argo | Argo CD app of apps | `screenshots/04-argocd.png` |
| Self-managed cluster on-prem | k3s host by Ansible | `logs/k3s-nodes.txt` |
| Kafka on Kubernetes | Strimzi | `logs/kafka-events.txt` |
| Python or Go with TDD | `platformctl/` test-first history | `logs/tdd-history.txt` |
| On-call and incident response | Alertmanager rule, runbook | `docs/runbooks/runner-queue.md` |
| Observability | Prometheus, Grafana | `screenshots/02-grafana-scale.png` |

Mapped jobs (internal, kept out of the repo): 34, 39. Headline items: ARC runners on EKS, GitHub Actions, Terraform modules, guardrails, Artifactory, Argo CD, k3s.

## 3. Architecture

```mermaid
flowchart LR
  GH[GitHub repo] -->|jobs| ARC[ARC controller on EKS]
  ARC --> RP[ephemeral runner pods]
  RP -->|push| AF[Artifactory]
  RP -->|events| K[(Kafka via Strimzi)]
  K --> CLI[platformctl]
  AC[Argo CD] -->|sync| EKS[EKS sample app]
  AC -->|sync| K3S[k3s host sample app]
  AF --> EKS & K3S
  TF[Terraform modules + Conftest] --> EKS & K3S & GH
  RP & ARC --> PR[Prometheus] --> GF[Grafana]
```

## 4. Repository layout

```
infra/modules/vpc  eks  runner-pool  k3s-host   infra/live/  infra/github/
policies/        Rego policies and fixtures
platform/arc  argocd  artifactory  strimzi  monitoring   (Helm values, apps)
ansible/         roles: k3s, hardening, patch
platformctl/     Go CLI
sample-app/      tiny HTTP service
.github/workflows/  scripts/  docs/  proof/
```

## 5. Features (end-to-end)

### F1: Ephemeral runners
- ARC runner scale set `eks-ephemeral` (min 0, max 6) registered to this repository; runners on a dedicated node group.
- **Accept:** 20 dispatched jobs scale up and down to 0.

### F2: Build and artifacts
- Workflow builds `sample-app`, pushes the image and a tarball to Artifactory, emits a build event to Kafka.
- **Accept:** the artifact list shows the new version.

### F3: Terraform modules and guardrails
- Modules with `terraform test` and examples; CI runs plan, converts it to JSON and runs Conftest; apply needs the `prod` environment approval.
- **Accept:** one plan blocked with the policy messages, the fixed plan passes.

### F4: GitHub as code
- Terraform GitHub provider manages this repository's ruleset (required checks), environments and Actions variables.
- **Accept:** `terraform plan` shows no drift after apply.

### F5: Delivery to two clusters
- Argo CD ApplicationSet targets EKS and the k3s host (installed and hardened by Ansible).
- **Accept:** both endpoints return the same version string.

### F6: Self-service CLI and on-call
- `platformctl runners status`, `platformctl stats` (consumes Kafka), `platformctl new-repo-config` (renders module input); Alertmanager alert when queue time is above 2 minutes, linked runbook.
- **Accept:** CLI output and the alert are saved.

## 6. Data model

- Kafka topic `build-events{repo, run_id, job, status, queued_s, duration_s, ts}`
- Terraform state per module root (local, gitignored)

## 7. Interfaces

- **CLI:** `platformctl runners status | stats | new-repo-config`
- **Metrics:** ARC controller and listener metrics, `sample-app /metrics`
- **Workflows:** `ci.yml` (cloud-free), `burst.yml` (self-hosted, `workflow_dispatch`), `infra-plan.yml`

## 8. Test plan

| Layer | Test |
|---|---|
| Go | `go test` (TDD for two commands) |
| Terraform | `terraform test`, tflint, `terraform validate` |
| Policy | Conftest pass and fail fixtures |
| Ansible | check mode against a container, then apply |
| Charts | `helm lint` for values |
| Headline | burst of 20 jobs with scale log |

## 9. Phase 1: Local

kind runs ARC (registered to this repo with the `gh` token), Artifactory, Strimzi, Argo CD and monitoring; a Docker container stands in for the k3s host (k3s in Docker). Self-hosted jobs run on kind.

- [ ] `tests/`: go-test, terraform-test, conftest, ansible-check
- [ ] `logs/`: actions-runs, runner-pods, conftest-blocked, kafka-events, k3s-nodes, tdd-history
- [ ] `screenshots/01-actions-burst.png`, `02-grafana-scale.png`, `03-artifactory.png`, `04-argocd.png`, `05-ci.png`

## 10. Phase 2: Cloud (AWS)

| Local | AWS |
|---|---|
| kind | EKS with a runner node group |
| k3s in Docker | k3s on an EC2 instance (Ansible over SSM, no SSH) |
| local images | ECR mirror plus Artifactory pod |
| local cache | S3 build cache |

`scripts/deploy.sh`:
1. `terraform apply` from `infra/live` (VPC, EKS, runner pool, k3s host, ECR, S3, IRSA).
2. Install ARC, Artifactory, Strimzi, Argo CD and monitoring with Helm; register the k3s cluster in Argo CD.
3. Run Ansible on the k3s host through SSM.
4. Dispatch the burst workflow and capture scale and delivery proof.

- [ ] `screenshots/01-cloud-actions-burst.png`, `02-cloud-grafana-scale.png`, `03-cloud-argocd.png`
- [ ] `logs/cloud-runner-pods.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` deletes the runner scale set (no runner stays registered on GitHub), Argo CD apps and LoadBalancer services, empties ECR and S3, then destroys every module root. `verify-destroyed.sh` checks for no EKS cluster, EC2 instance, node group, load balancer, EBS volume, ECR repo or S3 bucket tagged for the project, and that `gh api repos/:owner/:repo/actions/runners` lists no self-hosted runner.

## 12. Out of scope

No GitHub Enterprise Server install, no org-wide runner groups, no Windows runners, no multi-account AWS.
