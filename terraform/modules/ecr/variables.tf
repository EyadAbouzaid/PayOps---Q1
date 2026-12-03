variable "repository_names" {
  description = "List of ECR repository names to create"
  type        = list(string)
}

variable "force_delete" {
  description = "Allow deleting ECR repositories containing images"
  type        = bool
  default     = false
}
