variable "aws_region" {
  description = "AWS region for PayOps EKS deployment"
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
  description = "Two public subnet CIDRs across AZ A & B (cost-optimized, no NAT Gateway)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "availability_zones" {
  description = "Availability zones in eu-north-1"
  type        = list(string)
  default     = ["eu-north-1a", "eu-north-1b"]
}

variable "kubernetes_version" {
  description = "Amazon EKS Kubernetes version (active standard support)"
  type        = string
  default     = "1.36"
}

variable "aws_lbc_chart_version" {
  description = "Helm chart version for AWS Load Balancer Controller"
  type        = string
  default     = "3.7.0"
}

variable "node_instance_types" {
  description = "EC2 instance types for the EKS Managed Node Group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_capacity_type" {
  description = "EKS node capacity type (ON_DEMAND or SPOT)"
  type        = string
  default     = "ON_DEMAND"
}

variable "node_desired_size" {
  description = "Desired number of EKS worker nodes"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of EKS worker nodes"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of EKS worker nodes"
  type        = number
  default     = 4
}

variable "ecr_repository_url" {
  description = "Multi-tag ECR repository URL for PayOps B2B & B2C images"
  type        = string
  default     = "950219439587.dkr.ecr.eu-north-1.amazonaws.com/payops"
}

variable "db_name" {
  description = "Initial PostgreSQL database name on payops-db"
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
  description = "CloudWatch log retention in days"
  type        = number
  default     = 14
}

variable "enable_aws_lbc_helm" {
  description = "Install AWS Load Balancer Controller via Helm into kube-system"
  type        = bool
  default     = true
}
