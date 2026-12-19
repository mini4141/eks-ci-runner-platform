variable "name" {
  description = "Node group name."
  type        = string
  default     = "runners"
}

variable "cluster_name" {
  description = "EKS cluster the pool joins."
  type        = string
}

variable "node_role_arn" {
  description = "Node IAM role (from the eks module)."
  type        = string
}

variable "subnet_ids" {
  description = "Subnets for runner nodes."
  type        = list(string)
}

variable "instance_type" {
  description = "Runner node instance type."
  type        = string
  default     = "t3.large"
}

variable "capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
  default     = "ON_DEMAND"
  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.capacity_type)
    error_message = "capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "min_size" {
  description = "Minimum nodes (0 lets the pool scale to zero)."
  type        = number
  default     = 0
}

variable "max_size" {
  description = "Maximum nodes."
  type        = number
  default     = 3
}

variable "template_memory" {
  description = "Memory advertised to cluster-autoscaler for scale-from-zero."
  type        = string
  default     = "8Gi"
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
