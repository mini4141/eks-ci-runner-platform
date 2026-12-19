# A team's infrastructure change, planned in CI without cloud credentials and checked by Conftest.
# The `demo/noncompliant` branch breaks it on purpose (untagged, public bucket, SSH open to the world).
terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

# Offline plan: fake credentials, no API calls (no data sources, no refresh).
provider "aws" {
  region                      = "ap-southeast-2"
  access_key                  = "plan-only"
  secret_key                  = "plan-only"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

locals {
  tags = {
    Project   = "eks-ci-runner-platform"
    Ephemeral = "true"
    ManagedBy = "terraform"
    Owner     = "alvieirvansyah"
  }
}

resource "aws_s3_bucket" "reports" {
  bucket = "ecrp-team-reports-example"
}

resource "aws_s3_bucket_public_access_block" "reports" {
  bucket                  = aws_s3_bucket.reports.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_security_group" "app" {
  name        = "ecrp-team-app"
  description = "team app"
  vpc_id      = "vpc-00000000000000000"
  tags        = local.tags

  ingress {
    description = "SSH for debugging"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from the office"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["203.0.113.0/24"]
  }
}
