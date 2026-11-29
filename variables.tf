variable "aws_region" {
  description = "AWS region for PayOps deployment"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Project prefix for AWS resources"
  type        = string
  default     = "payops"
}

variable "environment" {
  description = "Deployment environment (dev, prod)"
  type        = string
  default     = "prod"
}

variable "vpc_cidr" {
  description = "CIDR block for the PayOps VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Two public subnet CIDRs across AZ A & B"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "availability_zones" {
  description = "Availability zones in eu-north-1"
  type        = list(string)
  default     = ["eu-north-1a", "eu-north-1b"]
}

variable "ecr_repository_url" {
  description = "Multi-tag ECR repository URL for PayOps B2B & B2C images"
  type        = string
  default     = "950219439587.dkr.ecr.eu-north-1.amazonaws.com/payops"
}

variable "db_name" {
  description = "Initial PostgreSQL database name"
  type        = string
  default     = "payops"
}

variable "db_username" {
  description = "PostgreSQL master username"
  type        = string
  default     = "payops"
}

variable "db_password" {
  description = "PostgreSQL master password"
  type        = string
  sensitive   = true
}

variable "db_instance_class" {
  description = "RDS PostgreSQL instance class"
  type        = string
  default     = "db.t4g.micro"
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days for /ecs/payops"
  type        = number
  default     = 14
}

variable "payops_api_key" {
  description = "B2B PayOps API key used by b2c-web and b2c-commerce"
  type        = string
  sensitive   = true
  default     = "sk_test_demo_000000000000000000000000"
}

variable "gateway_webhook_secret" {
  description = "HMAC-SHA256 webhook signing secret shared between PayOps Control Center and b2c-commerce"
  type        = string
  sensitive   = true
}

variable "commerce_service_token" {
  description = "Internal service token between b2c-web and b2c-commerce"
  type        = string
  sensitive   = true
}

variable "identity_service_token" {
  description = "Internal service token between b2c-commerce and b2c-identity"
  type        = string
  sensitive   = true
}

variable "desired_count" {
  description = "Default desired Fargate task count per service"
  type        = number
  default     = 1
}
