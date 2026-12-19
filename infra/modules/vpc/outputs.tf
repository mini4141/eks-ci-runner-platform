output "vpc_id" {
  description = "VPC id."
  value       = aws_vpc.this.id
}

output "cidr" {
  description = "VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet ids, one per AZ."
  value       = aws_subnet.public[*].id
}
