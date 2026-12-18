variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "eks_cluster_role_arn" {
  type = string
}

variable "eks_node_role_arn" {
  type = string
}

variable "node_instance_types" {
  type = list(string)
}

variable "node_capacity_type" {
  type = string
}

variable "node_desired_size" {
  type = number
}

variable "node_min_size" {
  type = number
}

variable "node_max_size" {
  type = number
}

variable "log_retention_days" {
  type = number
}

variable "enable_ingress_nginx" {
  type = bool
}

variable "ingress_nginx_chart_version" {
  type = string
}

variable "enable_argocd" {
  type = bool
}

variable "argocd_chart_version" {
  type = string
}

variable "argocd_service_type" {
  type = string
}

variable "enable_eso_irsa" {
  type = bool
}

variable "eso_secret_prefixes" {
  type = list(string)
}
