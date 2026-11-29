variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "alb_sg_id" {
  type = string
}

variable "ecs_sg_id" {
  type = string
}

variable "ecs_task_execution_role" {
  type = string
}

variable "ecs_task_role" {
  type = string
}

variable "cloud_map_namespace_id" {
  type = string
}

variable "cloud_map_namespace_name" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}

variable "log_group_name" {
  type = string
}

variable "db_host" {
  type = string
}

variable "db_port" {
  type = number
}

variable "db_name" {
  type = string
}

variable "db_username" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "efs_file_system_id" {
  type = string
}

variable "efs_mount_target_ids" {
  type = list(string)
}

variable "payops_api_key" {
  type      = string
  sensitive = true
}

variable "gateway_webhook_secret" {
  type      = string
  sensitive = true
}

variable "commerce_service_token" {
  type      = string
  sensitive = true
}

variable "identity_service_token" {
  type      = string
  sensitive = true
}

variable "desired_count" {
  type = number
}
