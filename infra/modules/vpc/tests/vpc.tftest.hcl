mock_provider "aws" {}

variables {
  name = "test"
  azs  = ["ap-southeast-2a", "ap-southeast-2b"]
  tags = { Project = "eks-ci-runner-platform" }
}

run "one_public_subnet_per_az_and_no_nat" {
  command = plan
  assert {
    condition     = length(aws_subnet.public) == 2
    error_message = "expected one public subnet per AZ"
  }
  assert {
    condition     = aws_subnet.public[0].cidr_block == "10.60.0.0/20" && aws_subnet.public[1].map_public_ip_on_launch
    error_message = "unexpected subnet layout"
  }
  assert {
    condition     = aws_vpc.this.tags["Project"] == "eks-ci-runner-platform"
    error_message = "tags not applied"
  }
}

run "rejects_a_single_az" {
  command = plan
  variables {
    azs = ["ap-southeast-2a"]
  }
  expect_failures = [var.azs]
}
