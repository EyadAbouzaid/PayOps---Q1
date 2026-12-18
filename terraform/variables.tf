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
  description = "Amazon EKS Kubernetes version"
  type        = string
  default     = "1.36"
}

variable "node_instance_types" {
  description = "EC2 instance types for the EKS Managed Node Group"
  type        = list(string)
  default     = ["m7i-flex.large"]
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

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 14
}

variable "b2b_namespace" {
  description = "Verified Kubernetes namespace for PayOps B2B control plane"
  type        = string
  default     = "payops-control"
}

variable "b2c_namespace" {
  description = "Verified Kubernetes namespace for Ecommerce B2C workloads"
  type        = string
  default     = "ecommerce"
}

variable "ecr_repositories" {
  description = "List of ECR repositories matching the 8 verified application images"
  type        = list(string)
  default = [
    "payops-backend",
    "payops-worker",
    "payops-frontend",
    "payops-mock-psp",
    "ecommerce-commerce",
    "ecommerce-identity",
    "ecommerce-web",
    "ecommerce-worker"
  ]
}

variable "ecr_force_delete" {
  description = "Allow deleting ECR repositories even when images exist (true for dev, false for prod)"
  type        = bool
  default     = false
}

variable "enable_ingress_nginx" {
  description = "Install NGINX Ingress Controller via Helm into ingress-nginx namespace"
  type        = bool
  default     = true
}

variable "ingress_nginx_chart_version" {
  description = "Optional pinned Helm chart version for ingress-nginx"
  type        = string
  default     = null
}

variable "enable_argocd" {
  description = "Install Argo CD via Helm into argocd namespace for GitOps"
  type        = bool
  default     = true
}

variable "argocd_chart_version" {
  description = "Optional pinned Helm chart version for argo-cd"
  type        = string
  default     = null
}

variable "argocd_service_type" {
  description = "Kubernetes Service type for argocd-server (ClusterIP for port-forward, or LoadBalancer)"
  type        = string
  default     = "ClusterIP"
}

variable "enable_eso_irsa" {
  description = "Create the IRSA role the External Secrets Operator uses to read AWS Secrets Manager"
  type        = bool
  default     = true
}

variable "eso_secret_prefixes" {
  description = "Secrets Manager name prefixes the External Secrets Operator may read (from the GitOps SecretStore manifests)"
  type        = list(string)
  default     = ["payops/prod/", "ecommerce/prod/", "monitoring/prod/"]
}

variable "enable_s3_invoices" {
  description = "Provision S3 bucket + IRSA for invoices (keep false until @aws-sdk/client-s3 is added to backend/worker code)"
  type        = bool
  default     = false
}

variable "invoices_service_account_name" {
  description = "Kubernetes ServiceAccount name bound via IRSA to the S3 invoices bucket (when enable_s3_invoices = true)"
  type        = string
  default     = "payops-invoices-sa"
}

variable "invoices_bucket_force_destroy" {
  description = "Allow Terraform to delete S3 invoices bucket when non-empty"
  type        = bool
  default     = false
}
