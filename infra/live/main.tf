# Live environment: composes the reusable modules into the AWS showcase (VPC, EKS, runner pool, k3s host),
# plus ECR, the S3 build cache and IRSA roles. State is local and gitignored.
terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = local.tags
  }
}

locals {
  name = "eks-ci-runner-platform"
  tags = {
    Project   = "eks-ci-runner-platform"
    Ephemeral = "true"
    ManagedBy = "terraform"
    Owner     = "alvieirvansyah"
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

module "vpc" {
  source = "../modules/vpc"
  name   = local.name
  azs    = slice(data.aws_availability_zones.available.names, 0, 2)
  tags   = local.tags
}

module "eks" {
  source              = "../modules/eks"
  name                = local.name
  subnet_ids          = module.vpc.public_subnet_ids
  public_access_cidrs = [var.operator_cidr]
  # t3.medium (4 GiB) ran out of memory with Artifactory + Kafka + monitoring; t3.large is the smallest that holds them.
  system_instance_type = "t3.large"
  tags                 = local.tags
}

module "runner_pool" {
  source        = "../modules/runner-pool"
  cluster_name  = module.eks.cluster_name
  node_role_arn = module.eks.node_role_arn
  subnet_ids    = module.vpc.public_subnet_ids
  max_size      = 3
  tags          = local.tags
}

module "k3s_host" {
  source              = "../modules/k3s-host"
  name                = "${local.name}-k3s"
  vpc_id              = module.vpc.vpc_id
  vpc_cidr            = module.vpc.cidr
  subnet_id           = module.vpc.public_subnet_ids[0]
  app_cidrs           = [var.operator_cidr]
  transfer_bucket_arn = aws_s3_bucket.cache.arn
  tags                = local.tags
}

resource "aws_ecr_repository" "this" {
  for_each             = toset(["sample-app", "ecrp-runner"])
  name                 = "${local.name}/${each.key}"
  force_delete         = true
  image_tag_mutability = "MUTABLE"
  image_scanning_configuration {
    scan_on_push = true
  }
  tags = local.tags
}

resource "aws_s3_bucket" "cache" {
  bucket        = "${local.name}-cache-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
  tags          = local.tags
}

resource "aws_s3_bucket_public_access_block" "cache" {
  bucket                  = aws_s3_bucket.cache.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "cache" {
  bucket = aws_s3_bucket.cache.id
  rule {
    id     = "expire-cache"
    status = "Enabled"
    filter {}
    expiration {
      days = 1
    }
  }
}
