# Terraform modules for other teams

Four modules under `infra/modules/`, each with variables and outputs documented, a `terraform test` suite (mock AWS provider, no credentials needed) and tflint. `infra/live` is the reference consumer.

| Module | What it creates | Key inputs | Key outputs |
|---|---|---|---|
| `vpc` | VPC, two public subnets in two AZs, internet gateway, routes; no NAT gateway | `name`, `cidr`, `azs` (at least 2, validated) | `vpc_id`, `public_subnet_ids`, `cidr` |
| `eks` | EKS control plane (access entries), system node group, shared node role, OIDC provider for IRSA | `name`, `subnet_ids`, `kubernetes_version`, `public_access_cidrs` | `cluster_name`, `node_role_arn`, `oidc_provider_arn`, `oidc_issuer` |
| `runner-pool` | Tainted, labelled node group for CI runners that scales from 0, with cluster-autoscaler template tags on the ASG | `cluster_name`, `node_role_arn`, `subnet_ids`, `instance_type`, `min_size`, `max_size`, `capacity_type` (validated) | `node_group_name`, `autoscaling_group_name` |
| `k3s-host` | One EC2 instance for an on-prem style k3s server: IMDSv2, no key pair, no SSH, SSM role, k3s API open only to the VPC | `vpc_id`, `vpc_cidr`, `subnet_id`, `app_cidrs` (0.0.0.0/0 refused), `transfer_bucket_arn` | `instance_id`, `private_ip`, `public_ip` |

## Onboarding a repository

```bash
platformctl new-repo-config --repo payments-api --team payments --max-runners 4 --checks ci,lint > infra/live/payments-api.auto.tfvars
```

Open a branch with the generated file. The `infra-plan` workflow plans the change without cloud credentials and runs Conftest (tags, no public buckets, no SSH from the internet). Merging needs the `ci` check; applying needs a reviewer on the `prod` environment.

## Using a module

```hcl
module "runner_pool" {
  source        = "git::https://github.com/mini4141/eks-ci-runner-platform.git//infra/modules/runner-pool?ref=main"
  cluster_name  = module.eks.cluster_name
  node_role_arn = module.eks.node_role_arn
  subnet_ids    = module.vpc.public_subnet_ids
  max_size      = 3
  tags          = local.tags
}
```
