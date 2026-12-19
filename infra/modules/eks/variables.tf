variable "name" {
  description = "Cluster name."
  type        = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version."
  type        = string
  default     = "1.35"
}

variable "subnet_ids" {
  description = "Subnets for the control plane ENIs and the system nodes."
  type        = list(string)
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "system_instance_type" {
  description = "Instance type of the system node group."
  type        = string
  default     = "t3.medium"
}

variable "system_node_count" {
  description = "Fixed size of the system node group."
  type        = number
  default     = 2
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
