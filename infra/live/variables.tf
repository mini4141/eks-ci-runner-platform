variable "region" {
  description = "AWS region."
  type        = string
  default     = "ap-southeast-2"
}

variable "operator_cidr" {
  description = "Public IP of the operator PC as /32: EKS API and sample-app NodePort access."
  type        = string
}
