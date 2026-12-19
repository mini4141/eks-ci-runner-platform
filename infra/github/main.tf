# This repository's GitHub settings as code: ruleset on main, the prod approval environment, Actions variables.
# The token comes from `gh auth token` through GITHUB_TOKEN at run time; it is never written to state or outputs.
terraform {
  required_version = ">= 1.9"
  required_providers {
    github = { source = "integrations/github", version = "~> 6.6" }
  }
}

provider "github" {
  owner = var.owner
}

data "github_user" "owner" {
  username = var.owner
}

resource "github_repository_ruleset" "main" {
  name        = "main-guardrails"
  repository  = var.repository
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  # Repository admins (the platform team) may bypass, so the operator can push phase commits.
  bypass_actors {
    actor_id    = 5
    actor_type  = "RepositoryRole"
    bypass_mode = "always"
  }

  rules {
    deletion         = true
    non_fast_forward = true
    required_status_checks {
      strict_required_status_checks_policy = false
      dynamic "required_check" {
        for_each = var.required_checks
        content {
          context = required_check.value
        }
      }
    }
  }
}

resource "github_repository_environment" "prod" {
  repository          = var.repository
  environment         = "prod"
  prevent_self_review = false
  reviewers {
    users = [data.github_user.owner.id]
  }
  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "prod_main" {
  repository     = var.repository
  environment    = github_repository_environment.prod.environment
  branch_pattern = "main"
}

resource "github_actions_variable" "this" {
  for_each      = var.actions_variables
  repository    = var.repository
  variable_name = each.key
  value         = each.value
}
