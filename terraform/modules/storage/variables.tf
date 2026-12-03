variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "oidc_provider_arn" {
  type = string
}

variable "oidc_provider_url" {
  type = string
}

variable "b2b_namespace" {
  type = string
}

variable "invoices_service_account_name" {
  type = string
}

variable "force_destroy" {
  type    = bool
  default = false
}
