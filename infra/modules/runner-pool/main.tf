# Dedicated node group for ephemeral CI runners: scales 0..max, tainted so only runner pods land on it.
# The ASG tags let cluster-autoscaler scale the group up from zero.
resource "aws_eks_node_group" "runners" {
  cluster_name    = var.cluster_name
  node_group_name = var.name
  node_role_arn   = var.node_role_arn
  subnet_ids      = var.subnet_ids
  instance_types  = [var.instance_type]
  capacity_type   = var.capacity_type
  labels          = { role = "runners" }

  taint {
    key    = "runners"
    value  = "true"
    effect = "NO_SCHEDULE"
  }

  scaling_config {
    min_size     = var.min_size
    max_size     = var.max_size
    desired_size = var.min_size
  }

  tags = merge(var.tags, {
    "k8s.io/cluster-autoscaler/enabled"             = "true"
    "k8s.io/cluster-autoscaler/${var.cluster_name}" = "owned"
  })

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }
}

locals {
  asg_tags = merge(var.tags, {
    "k8s.io/cluster-autoscaler/enabled"                        = "true"
    "k8s.io/cluster-autoscaler/${var.cluster_name}"            = "owned"
    "k8s.io/cluster-autoscaler/node-template/label/role"       = "runners"
    "k8s.io/cluster-autoscaler/node-template/taint/runners"    = "true:NoSchedule"
    "k8s.io/cluster-autoscaler/node-template/resources/memory" = var.template_memory
  })
}

resource "aws_autoscaling_group_tag" "template" {
  for_each               = local.asg_tags
  autoscaling_group_name = aws_eks_node_group.runners.resources[0].autoscaling_groups[0].name
  tag {
    key                 = each.key
    value               = each.value
    propagate_at_launch = false
  }
}
