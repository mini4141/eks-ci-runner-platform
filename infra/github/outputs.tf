output "ruleset_id" {
  description = "Ruleset id on main."
  value       = github_repository_ruleset.main.ruleset_id
}

output "environment" {
  description = "Approval environment name."
  value       = github_repository_environment.prod.environment
}
