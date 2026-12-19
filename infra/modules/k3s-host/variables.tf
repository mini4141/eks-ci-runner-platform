variable "name" {
  description = "Instance name prefix."
  type        = string
}

variable "vpc_id" {
  description = "VPC id."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR allowed to reach the k3s API."
  type        = string
}

variable "subnet_id" {
  description = "Public subnet for the host."
  type        = string
}

variable "instance_type" {
  description = "Instance type."
  type        = string
  default     = "t3.small"
}

variable "app_cidrs" {
  description = "CIDRs allowed to reach the sample-app NodePort."
  type        = list(string)
  default     = []
  validation {
    condition     = !contains(var.app_cidrs, "0.0.0.0/0")
    error_message = "Do not open the host to the whole internet."
  }
}

variable "app_node_port" {
  description = "NodePort of the sample app."
  type        = number
  default     = 30080
}

variable "transfer_bucket_arn" {
  description = "S3 bucket the Ansible SSM connection uses for file transfer."
  type        = string
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
