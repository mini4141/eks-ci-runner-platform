# CLAUDE.md — eks-ci-runner-platform

These are the engineering rules for Claude Code on this repository. You work **fully autonomously**. Don't stop to ask the user questions. When something is ambiguous, pick the simplest option that keeps every stack item in §2 covered. Record it in `docs/DECISIONS.md` (one line: date, decision, reason) and keep going. Read `SPECS.md` end to end before writing any code. It is the source of truth for features, architecture and proof.

## 1. Project at a glance

| | |
|---|---|
| Project | EKS CI Runner Platform: a self-service CI/CD platform: GitHub Actions self-hosted runners scaled on EKS by Actions Runner Controller, an Artifactory artifact store, GitHub settings and infrastructure as tested Terraform modules with OPA guardrails, Argo CD delivery to EKS and an on-prem k3s twin |
| Repo | public GitHub repo `eks-ci-runner-platform`. `origin` is already configured and the default branch is `main` |
| Target role | DevOps or CI platform engineer (GitHub Enterprise administration, GitHub Actions self-hosted runners on EKS with ARC, Artifactory, Linux, AWS EC2, EKS, IAM and VPC, Terraform), and an infrastructure platform engineer (reusable Terraform modules, CI guardrails and policy checks, Kubernetes with Helm and Argo, k3s on-prem, Kafka, Python or Go with TDD, on-call) |
| Pitch | Engineering teams wait on shared CI and ship unsafe infrastructure when guardrails are missing. Ephemeral GitHub Actions runners scale from zero on EKS, images and artifacts land in Artifactory, Terraform modules ship with tests and Conftest policies that gate every plan, and Argo CD delivers the same app to EKS and to an on-prem k3s cluster. The one provable behaviour is a burst of 20 jobs that scales runners from 0 to N and back to 0, while a non-compliant plan is blocked. |
| Cloud | AWS |
| Priority | **Breadth of the tech stack beats depth of business logic.** Every technology in §2 must appear in running code and be visible in the proof. Full validation, edge cases and complete domain rules are out of scope. |

## 2. Mandatory tech stack

| Area | Technology |
|---|---|
| Languages | Go 1.23 (`platformctl` self-service CLI, test-driven), Python 3.12 (runner health check), Bash, HCL, Rego |
| CI runners | GitHub Actions, Actions Runner Controller (runner scale sets, ephemeral runners) on Kubernetes |
| GitHub as code | Terraform GitHub provider: this repository's rulesets, environments with required reviewers, Actions variables |
| Artifacts | JFrog Artifactory (JFrog Container Registry edition) for Docker images and generic build artifacts |
| IaC | Terraform reusable modules (`vpc`, `eks`, `runner-pool`, `k3s-host`) with `terraform test` and tflint |
| Guardrails | OPA and Conftest policies on Terraform plans and Kubernetes manifests, required status checks and an approval gate |
| Delivery | Argo CD (app of apps, one ApplicationSet for two clusters), Helm |
| Kubernetes | kind locally, EKS in the cloud, k3s on one EC2 instance as the on-prem cluster |
| Config management | Ansible (k3s install, Linux hardening, patch play) |
| Messaging | Apache Kafka through the Strimzi operator (build events topic consumed by `platformctl stats`) |
| Observability | Prometheus, Grafana (runner queue time, job duration, scale events), Alertmanager with an on-call runbook |
| Cloud services | EKS, EC2, ECR, S3 (build cache), IAM and IRSA, VPC |
| Docs | Markdown, Mermaid |

Don't swap an item for an alternative. If a library is unavailable or broken, use the closest equivalent and log the swap in `docs/DECISIONS.md`.

## 3. Environment

- The host is a **Windows 11 PC**. Claude Code's shell is Git Bash, and the container runtime is Docker Desktop (WSL2 backend). Write automation as POSIX `bash` scripts under `scripts/` and use forward-slash paths. Add a `.gitattributes` with `* text=auto eol=lf` so scripts keep LF line endings.
- Prerequisites: Go 1.23, Python 3.12, Terraform, tflint, Conftest, Ansible (in a container), Docker Desktop, kind, kubectl, Helm, AWS CLI v2, `gh`. If one is missing, install it with `winget` or the official installer and record the version in `docs/DECISIONS.md`.
- The `gh` CLI is logged in to the owner's GitHub account. The AWS CLI v2 and Azure CLI are installed.
- Don't use Bitnami charts or images (their free catalogue has been retired). Use official upstream images and charts.

## 4. Cloud account rules

- Profile: **`deployer`** (shared by all projects; isolate by `eks-ci-runner-platform` in names and tags, and destroy only resources tagged or named for this project). Always pass it explicitly, either as `--profile deployer` or by exporting `AWS_PROFILE=deployer` inside the scripts. Never use the default profile or any other profile.
- Region: **`ap-southeast-2`** for everything except global services such as CloudFront and IAM.
- The profile has `PowerUserAccess` + `IAMFullAccess`. Start Phase 2 with `aws sts get-caller-identity --profile deployer`. If that fails, stop and write the reason at the top of `PROGRESS.md`.
- Tag every resource with `Project=eks-ci-runner-platform`, `Ephemeral=true`, `ManagedBy=<tool>` and `Owner=alvieirvansyah`.
- Use AWS only. Where a requirement names another hyperscaler, use the equivalent stated in `SPECS.md`.
- IaC: Terraform (`infra/`). Don't create resources by hand in the console: every cloud resource comes from code in `infra/`. Keep IaC state local and gitignored.
- Deployment runs **from this PC via scripts** (`scripts/deploy.sh`, `scripts/destroy.sh`). GitHub Actions only builds and tests, and never holds cloud credentials.

## 5. Phases and gates

Work strictly in order. A phase is done only when its proof exists (§8) and its items are ticked in `PROGRESS.md`. Commit and push at the end of every phase.

1. **Phase 0, scaffold.** Set up the repo layout from `SPECS.md` §4. Create `README.md`, `PROGRESS.md` (copy every checklist item from `SPECS.md` §2 and §9–§11 into it), `docs/DECISIONS.md`, `.gitignore`, `.gitattributes`, `.env.example` and the CI workflow.
2. **Phase 1, local.** Build every feature in `SPECS.md` §5. Everything runs on this PC with Docker and local tooling, and makes **no cloud calls**: use the local stand-ins listed in `SPECS.md`. Run the full test suite, then capture proof into `proof/phase1-local/`. Phase 1 counts as "ready for next" only when `scripts/test-all.sh` is green, the CI run on `main` is green, and the proof index is complete.
3. **Phase 2, cloud showcase.** Deploy with `scripts/deploy.sh`, run the smoke/e2e tests against the cloud endpoints and capture proof into `proof/phase2-cloud/`. Keep the stack alive only as long as capturing takes, with a target of **under 2 hours**.
4. **Phase 3, destroy.** Right after capturing, run `scripts/destroy.sh` and then `scripts/verify-destroyed.sh`, and save the output to `proof/phase3-destroy/`. This phase is **mandatory even if Phase 2 partly failed**. Never end a session with cloud resources running.
5. **Phase 4, write-up.** Write `docs/PORTFOLIO.md`. It needs the problem, an architecture diagram (Mermaid), a stack → requirement table, the key screenshots (relative links into `proof/`), what was hard, the approximate cloud cost and how to reproduce. This file becomes a technical page on alvieirvansyah.com.

## 6. Engineering rules

- Keep it simple and conventional: idiomatic layout for each language, small modules, no premature abstraction, no dead code.
- Configure through environment variables, with a committed `.env.example`. Real `.env` files are gitignored.
- **Never commit secrets.** That includes credentials, IaC state, `.terraform/`, `cdk.out/`, kubeconfigs, private keys and certificates. Generate local dev keys and certs into a gitignored `.local/` folder.
- Every HTTP service exposes a health endpoint (`/healthz` or the framework idiom) and logs structured JSON to stdout.
- Pin versions: commit lockfiles and pin container images to at least a minor tag.
- Use one command for each job:
  - `scripts/dev-up.sh` starts everything locally and `scripts/dev-down.sh` stops it.
  - `scripts/seed.sh` loads demo data. Start-up may run it automatically so that demos never start empty.
  - `scripts/test-all.sh` runs every test layer.
  - `scripts/capture-proof.sh <phase>` captures the proof for a phase.
- Keep `README.md` current. It covers what the project is, the architecture diagram, a quickstart, deploy/destroy, a link to `proof/README.md` and `docs/PORTFOLIO.md`, and the CI badge.
- Leave the machine as you found it: when the work ends, remove this project's containers, volumes, images, kind clusters, build output and the cache growth, as in `guide/OPERATIONS-GUIDE.md` ("Disk stays the same"). Keep source, `proof/` and `docs/`.
- Don't put any hiring company's name anywhere in the repo. Describe the target role generically.
- `docs/AI_USAGE.md`: briefly note how AI coding tools were used and how their output was reviewed and tested.

## 7. Testing rules

- Tests are **shallow by design**: one happy-path test per feature or flow is enough. Don't write exhaustive validation or edge-case tests.
- Required layers: Go unit tests written test-first for `platformctl`, `terraform test` for every module, tflint, Conftest policy tests (one pass and one fail fixture per policy), Ansible check mode, Helm lint, and the headline runner burst test.
- `scripts/test-all.sh` runs every local layer and exits non-zero on failure. CI runs every layer that doesn't need the cloud.
- Save test output as files (JUnit XML, an HTML report or a plain log) under the current phase's `proof/.../tests/`.

## 8. Proof rules

Proof is the deliverable. Use this folder layout:

```
proof/
  README.md                 # index: each artifact on one line, with what it proves
  phase1-local/
    screenshots/            # PNG, named NN-what-it-shows.png
    logs/                   # captured service logs and CLI output
    tests/                  # test reports
  phase2-cloud/
    screenshots/  logs/  tests/
    resources.txt           # deployed cloud resources (from IaC outputs / describe calls)
  phase3-destroy/
    verify-destroyed.txt
```

- Capture screenshots with a script (`scripts/capture-proof.sh`, driving Playwright headless), never by hand, so they can be reproduced. The screenshots listed in `SPECS.md` are the minimum.
- There is no cloud console login, so render cloud-side visuals from the CLI (metric graph images where the CLI offers them, otherwise `describe`/`list` output saved as logs).
- Before saving logs or CLI output, redact account/subscription/project IDs, access keys, tokens, passwords and the deployer's public IP.
- Proof must show the system **working**, with real data flowing through it, and not just "deployed".

## 9. Cost and safety guardrails

- Use the smallest viable sizes: EKS with two t3.medium nodes plus a runner node group of t3.large from 0 to 3, one t3.small EC2 for k3s, all in public subnets with no NAT gateway; Artifactory (JFrog Container Registry), Kafka and Prometheus as single pods.
- **No NAT gateways or firewall appliances.** Also no HA or multi-zone databases, provisioned IOPS, reserved capacity, domains, or Marketplace subscriptions.
- Databases: delete protection off, skip the final snapshot, minimal backup retention. Buckets and registries are force-destroyable. Log retention 1 day, created by IaC so it is destroyed with it.
- Public app endpoints are fine for the showcase. Keep databases private. Don't open SSH or database ports to the internet and don't use SSH at all.
- Don't send real emails or SMS, and don't call paid third-party APIs. Anything external is mocked unless `SPECS.md` says otherwise.
- `scripts/destroy.sh` must be idempotent and safe to re-run. It first removes anything that would block the destroy (deregister the runner scale set (scale to 0 and delete the ARC resources so no GitHub runner stays registered), delete Argo CD applications and LoadBalancer services, empty ECR and the S3 cache bucket).
- `scripts/verify-destroyed.sh` lists anything still tagged Project=eks-ci-runner-platform through the tagging API and runs the specific checks in `SPECS.md` §11. It exits non-zero if anything billable remains. Tag/label indexes can lag by minutes, so confirm each hit with a direct describe call before failing.

## 10. Git and CI

- Use Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `infra:`, `chore:`). Commit small and often, and push to `origin main` at least at the end of every phase.
- `.github/workflows/ci.yml` runs build, lint and the cloud-free tests on every push and pull request. Keep it green.
- Never force-push `main`. Never commit build output, dependency folders (`node_modules`, `target`, `bin`, `obj`, `.venv`) or state files.

## 11. Project-specific rules

- Headline: dispatch 20 jobs of the sample workflow; ARC scales runner pods from 0 to at most 6 and back to 0 within 10 minutes; Grafana shows queue time and the scale curve. Save the Actions run list and the pod events.
- Runner security: self-hosted runners serve only `workflow_dispatch` and pushes to `main` of this repository, never `pull_request` from forks; runners are ephemeral and run as non-root.
- The GitHub token for ARC and the GitHub provider comes from `gh auth token` at deploy time into a Kubernetes secret and environment variable; it is never written to disk in the repo or to Terraform state outputs.
- Guardrails: Conftest blocks a plan with an untagged resource, a public S3 bucket or a security group open to 0.0.0.0/0 on SSH; show one blocked plan and its fixed version.
- Argo CD deploys the same sample app to EKS and to the k3s host from one ApplicationSet; both URLs answer the same version string.
- `platformctl` is built test-first: commit the failing test before the code for at least two commands (`runners status`, `stats`), so the history shows TDD.

## 12. Definition of done

- [ ] Every stack item in §2 is used in running code. Cross-check with the coverage matrix in `SPECS.md` §2 and tick each row in `PROGRESS.md`.
- [ ] Phase 1 proof is complete, and all tests are green locally and in CI.
- [ ] Phase 2 proof is complete: cloud screenshots, a cloud test run and the resource list.
- [ ] Phase 3: everything is destroyed and `verify-destroyed.txt` shows nothing billable left.
- [ ] `docs/PORTFOLIO.md` and `README.md` are written, and everything is committed and pushed.
