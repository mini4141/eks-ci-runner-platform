# EKS CI Runner Platform

**Self-service CI/CD for an engineering organisation: ephemeral GitHub Actions runners that scale from zero on EKS, an Artifactory artifact store, Terraform modules and GitHub settings as tested code behind policy gates, and Argo CD delivery to a cloud cluster and an on-prem k3s twin.**

## The problem

Shared CI is either too small (developers queue) or too big (idle runners cost money), and long-lived runners collect state and credentials. At the same time teams ship infrastructure changes that nobody checks: untagged resources, public buckets, SSH open to the internet. This platform answers both: runners exist only while a job runs, and every Terraform plan passes policy checks and an approval before it can be applied.

## What it does

1. A developer dispatches jobs. Actions Runner Controller (runner scale set `eks-ephemeral`, 0..6) starts one ephemeral, non-root runner pod per job on a dedicated, tainted node group that cluster-autoscaler grows from zero; each runner is deleted after its job.
2. Builds push the image (ko) and a binary tarball to Artifactory; in AWS the image is mirrored to ECR through IRSA and the Go build cache lives in S3.
3. Every job posts a build event (queue time, duration, status) to Kafka through the Strimzi bridge; `platformctl stats` reads it back.
4. Releases are GitOps: bumping `deploy/sample-app/values.yaml` makes one Argo CD ApplicationSet roll the same version out to EKS and to the k3s host.
5. Terraform modules (`vpc`, `eks`, `runner-pool`, `k3s-host`) ship with `terraform test` and tflint; plans are converted to JSON and checked by Conftest; applying needs a reviewer on the `prod` environment; `main` requires the `ci` check. The repository's own ruleset, environment and Actions variables are Terraform too.
6. Ansible hardens and patches the on-prem host and installs k3s, over SSM in AWS (no SSH anywhere).
7. Grafana shows the scale curve, queue time and job duration; Alertmanager pages when the p95 queue time passes 2 minutes, with a runbook.

## Architecture

```mermaid
flowchart LR
  subgraph GitHub
    REPO[repo: ruleset, prod env, variables<br/>managed by Terraform]
    WF[workflows: ci, burst, build, infra-plan]
  end
  subgraph EKS["EKS (kind locally)"]
    ARC[ARC controller + listener]
    RP[ephemeral runner pods<br/>runner node group 0..3]
    AF[Artifactory JCR + PostgreSQL]
    KF[(Kafka via Strimzi) + bridge]
    MON[Prometheus, Grafana, Alertmanager]
    ARGO[Argo CD app of apps<br/>ApplicationSet]
    APP1[sample-app]
    CA[cluster-autoscaler]
  end
  subgraph OnPrem["k3s host (EC2; container locally)"]
    APP2[sample-app]
  end
  WF -->|jobs| ARC --> RP
  RP --> AF
  RP --> ECR[(ECR)]
  RP --> S3[(S3 build cache)]
  RP --> KF --> CLI[platformctl stats]
  ARGO --> APP1
  ARGO --> APP2
  ECR --> APP1
  AF --> APP2
  RP -. pending pods .-> CA
  ARC --> MON
  ANS[Ansible over SSM] --> OnPrem
  TF[Terraform modules] --> CT{Conftest + prod approval} --> EKS & OnPrem & REPO
```

## Stack and the requirement it covers

| Requirement | How it is met | Proof |
|---|---|---|
| GitHub administration as code | Terraform GitHub provider: ruleset on `main` (required `ci`), `prod` environment with a required reviewer, Actions variables | [github-plan.txt](../proof/phase1-local/logs/github-plan.txt) |
| GitHub Actions, self-hosted runners | `burst` and `build` workflows on `eks-ephemeral`; only `workflow_dispatch` and `main` | [01-actions-burst.png](../proof/phase1-local/screenshots/01-actions-burst.png) |
| Runners on Kubernetes with ARC | gha-runner-scale-set 0.15.1, ephemeral, non-root, own node group | [runner-pods.txt](../proof/phase1-local/logs/runner-pods.txt) |
| Linux administration and hardening | Ansible `hardening` and `patch` roles | [ansible-run.txt](../proof/phase1-local/logs/ansible-run.txt) |
| AWS EC2, EKS, IAM, VPC, ECR, S3 | `infra/live` from the modules, IRSA for runners and cluster-autoscaler | [resources.txt](../proof/phase2-cloud/resources.txt) |
| Terraform at scale, reusable modules | four modules with `terraform test`, tflint, docs for consumers | [terraform-test.txt](../proof/phase1-local/tests/terraform-test.txt), [modules.md](modules.md) |
| Artifact management | Artifactory (JFrog Container Registry): Docker and generic repos | [03-artifactory.png](../proof/phase1-local/screenshots/03-artifactory.png) |
| CI guardrails, approval gates | Conftest on plans and manifests, required status check, `prod` reviewer | [conftest-blocked.txt](../proof/phase1-local/logs/conftest-blocked.txt) |
| Kubernetes with Helm and Argo | Helm for every component, Argo CD app of apps + one ApplicationSet for two clusters | [04-argocd.png](../proof/phase1-local/screenshots/04-argocd.png) |
| Self-managed cluster on-prem | k3s installed by Ansible on a plain Ubuntu host | [k3s-nodes.txt](../proof/phase1-local/logs/k3s-nodes.txt) |
| Kafka on Kubernetes | Strimzi 1.4 (KRaft), `build-events` topic, HTTP bridge | [kafka-events.txt](../proof/phase1-local/logs/kafka-events.txt) |
| Go or Python with TDD | `platformctl` (Go 1.23) with failing tests committed first; Python health check | [tdd-history.txt](../proof/phase1-local/logs/tdd-history.txt) |
| On-call and incident response | `RunnerQueueTimeHigh` alert, on-call webhook, runbook | [alerting.txt](../proof/phase1-local/logs/alerting.txt), [runbook](runbooks/runner-queue.md) |
| Observability | Prometheus scraping the ARC listener, Grafana dashboard | [02-grafana-scale.png](../proof/phase1-local/screenshots/02-grafana-scale.png) |

## Results

- **Headline (local):** 20 jobs, all green; runner pods 0 -> 6 -> 0 in 530 s (limit 600 s); Grafana shows the curve.
- **Guardrail:** the non-compliant change is blocked with four messages (missing tags, two public-bucket settings, SSH open to 0.0.0.0/0); the fixed change passes; the same branch fails `infra-plan` and `ci` on GitHub.
- **On-call:** during the burst the p95 queue time reached 138 s; the alert fired and the webhook received the page with the runbook link.
- **GitOps:** release v1.0.1 was built on the runners and rolled out by one ApplicationSet; both clusters answered `"version":"v1.0.1"`.

- **Headline (AWS):** the same 20-job burst on EKS: all green; cluster-autoscaler grew the tainted runner node group from 0 to 1 t3.large, runner pods went 0 -> 6 -> 0 in 473 s.
- **AWS delivery:** the live Terraform plan passed the same Conftest gate before apply; Ansible installed and hardened k3s on the EC2 host over SSM (no SSH, no key pair); one ApplicationSet put v1.0.1 on EKS (image from the ECR mirror, behind a load balancer) and on the k3s host (image from Artifactory); both answered `"version":"v1.0.1"`. The build job mirrored the image to ECR and used the S3 build cache through IRSA.
- **Missing from the cloud proof:** Grafana and Argo CD screenshots from EKS. A network outage on the operator PC stopped the session during capture, the cloud window reached its 2-hour limit, and the stack was destroyed first, as the rules require. The local proof has both screenshots; the cloud run is shown by the burst samples, the Actions runs and the endpoint checks.

## Screenshots

![Runner burst on GitHub Actions](../proof/phase1-local/screenshots/01-actions-burst.png)
![Grafana: scale curve, queue time, job duration](../proof/phase1-local/screenshots/02-grafana-scale.png)
![Artifactory](../proof/phase1-local/screenshots/03-artifactory.png)
![Argo CD: two clusters from one ApplicationSet](../proof/phase1-local/screenshots/04-argocd.png)
![Conftest blocks the non-compliant branch](../proof/phase1-local/screenshots/06-conftest-blocked.png)
![Alertmanager: runner queue alert firing](../proof/phase1-local/screenshots/08-alertmanager-firing.png)

## What was hard

- **Artifactory on a laptop.** Version 7.161 refuses its embedded Derby DB, runs nine services, raced generating its own master key, and needed its side JVMs capped to stay under 4.5 GiB. Fixed with a PostgreSQL pod, a master and join key supplied from a secret, and `JAVA_TOOL_OPTIONS`.
- **Pull credentials and registry mirrors.** containerd did not pass a pod's pull secret to a mirror endpoint, so images are referenced by the registry endpoint itself; k3s gets its credentials in `registries.yaml` from Ansible.
- **Measuring the headline honestly.** The burst test samples runner pods every 5 s and fails unless pods go 0 -> (1..6) -> 0 within 10 minutes and every job succeeds.
- **An on-prem host in a container.** k3s needs cgroup v2 delegation and a real init to reap its processes; the container gets only that plumbing, and everything else is Ansible.
- **Policy gates without cloud credentials in CI.** The team change plans offline (`-refresh=false`, fake credentials, no data sources), so GitHub Actions can run Conftest without any AWS access.

## Cost

About **USD 1** for one cloud window of 2 h 32 min (09:09 to 11:41 UTC, longer than planned because of a network outage on the PC): EKS control plane, two system nodes (first t3.medium, then t3.large after the medium nodes ran out of memory), one t3.large runner node for the bursts, one t3.small k3s host, two load balancers, ECR and S3 at a few MB. No NAT gateway, no databases outside the cluster.

## Reproduce

See the [README](../README.md): `scripts/dev-up.sh`, `scripts/test-all.sh`, then `scripts/deploy.sh`, `scripts/burst-test.sh cloud 20`, `scripts/capture-proof.sh phase2`, `scripts/destroy.sh`, `scripts/verify-destroyed.sh`.
