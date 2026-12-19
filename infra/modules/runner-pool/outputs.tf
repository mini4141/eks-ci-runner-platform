output "node_group_name" {
  description = "Runner node group name."
  value       = aws_eks_node_group.runners.node_group_name
}

output "autoscaling_group_name" {
  description = "Backing ASG name."
  value       = aws_eks_node_group.runners.resources[0].autoscaling_groups[0].name
}
