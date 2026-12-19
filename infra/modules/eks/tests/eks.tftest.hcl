mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/test" }
  }
  mock_resource "aws_eks_cluster" {
    defaults = {
      identity = [{ oidc = [{ issuer = "https://oidc.eks.ap-southeast-2.amazonaws.com/id/TEST" }] }]
    }
  }
}

variables {
  name       = "test"
  subnet_ids = ["subnet-a", "subnet-b"]
  tags       = { Project = "eks-ci-runner-platform" }
}

run "cluster_uses_api_auth_and_two_system_nodes" {
  command = plan
  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API"
    error_message = "access entries (API mode) expected"
  }
  assert {
    condition     = aws_eks_node_group.system.scaling_config[0].desired_size == 2 && contains(aws_eks_node_group.system.instance_types, "t3.medium")
    error_message = "system node group should be 2 x t3.medium"
  }
}

run "oidc_issuer_output_has_no_scheme" {
  command = apply
  assert {
    condition     = output.oidc_issuer == "oidc.eks.ap-southeast-2.amazonaws.com/id/TEST"
    error_message = "issuer output should drop https://"
  }
}
