mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-12345678" }
  }
}

variables {
  name                = "test-k3s"
  vpc_id              = "vpc-1"
  vpc_cidr            = "10.60.0.0/16"
  subnet_id           = "subnet-a"
  app_cidrs           = ["203.0.113.10/32"]
  transfer_bucket_arn = "arn:aws:s3:::test-bucket"
  tags                = { Project = "eks-ci-runner-platform" }
}

run "no_ssh_imdsv2_and_api_only_from_vpc" {
  command = plan
  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required" && length([for r in [aws_vpc_security_group_ingress_rule.api] : r if r.from_port == 22]) == 0
    error_message = "host must require IMDSv2 and open no SSH port"
  }
  assert {
    condition     = aws_vpc_security_group_ingress_rule.api.cidr_ipv4 == "10.60.0.0/16" && aws_vpc_security_group_ingress_rule.api.from_port == 6443
    error_message = "k3s API should be reachable only from the VPC"
  }
}

run "refuses_world_open_app_port" {
  command = plan
  variables {
    app_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.app_cidrs]
}
