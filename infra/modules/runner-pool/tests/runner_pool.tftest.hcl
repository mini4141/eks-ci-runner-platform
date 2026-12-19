mock_provider "aws" {
  mock_resource "aws_eks_node_group" {
    defaults = {
      resources = [{ autoscaling_groups = [{ name = "eks-runners-asg" }] }]
    }
  }
}

variables {
  cluster_name  = "test"
  node_role_arn = "arn:aws:iam::111111111111:role/test-node"
  subnet_ids    = ["subnet-a", "subnet-b"]
  tags          = { Project = "eks-ci-runner-platform" }
}

run "pool_scales_from_zero_and_is_tainted" {
  command = apply
  assert {
    condition     = aws_eks_node_group.runners.scaling_config[0].min_size == 0 && aws_eks_node_group.runners.scaling_config[0].max_size == 3
    error_message = "runner pool should scale 0..3"
  }
  assert {
    condition     = one(aws_eks_node_group.runners.taint).key == "runners"
    error_message = "runner nodes must be tainted"
  }
  assert {
    condition     = aws_autoscaling_group_tag.template["k8s.io/cluster-autoscaler/node-template/label/role"].tag[0].value == "runners"
    error_message = "scale-from-zero template tag missing"
  }
}

run "rejects_unknown_capacity_type" {
  command = plan
  variables {
    capacity_type = "RESERVED"
  }
  expect_failures = [var.capacity_type]
}
