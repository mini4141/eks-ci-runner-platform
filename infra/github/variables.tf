variable "owner" {
  description = "Repository owner."
  type        = string
  default     = "mini4141"
}

variable "repository" {
  description = "Repository name."
  type        = string
  default     = "eks-ci-runner-platform"
}

variable "required_checks" {
  description = "Status checks required on main."
  type        = list(string)
  default     = ["ci"]
}

variable "actions_variables" {
  description = "Repository Actions variables read by the workflows."
  type        = map(string)
  default = {
    RUNNER_SCALE_SET   = "eks-ephemeral"
    BUILD_EVENTS_TOPIC = "build-events"
    ARTIFACT_REPO      = "generic-local"
    IMAGE_REPO         = "docker-local"
  }
}
