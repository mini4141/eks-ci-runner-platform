output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "ecr_repositories" {
  description = "ECR repository URLs by short name."
  value       = { for k, r in aws_ecr_repository.this : k => r.repository_url }
}

output "cache_bucket" {
  description = "S3 build cache bucket (also the Ansible SSM transfer bucket)."
  value       = aws_s3_bucket.cache.bucket
}

output "runner_role_arn" {
  description = "IRSA role for runner pods."
  value       = aws_iam_role.runner.arn
}

output "autoscaler_role_arn" {
  description = "IRSA role for cluster-autoscaler."
  value       = aws_iam_role.autoscaler.arn
}

output "runner_asg" {
  description = "Runner node group ASG."
  value       = module.runner_pool.autoscaling_group_name
}

output "k3s_instance_id" {
  description = "k3s host instance id."
  value       = module.k3s_host.instance_id
}

output "k3s_private_ip" {
  description = "k3s host private IP."
  value       = module.k3s_host.private_ip
}

output "k3s_public_ip" {
  description = "k3s host public IP."
  value       = module.k3s_host.public_ip
}
