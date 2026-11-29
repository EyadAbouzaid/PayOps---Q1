output "eks_cluster_name" {
  description = "Amazon EKS cluster name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Amazon EKS API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "eks_oidc_provider_arn" {
  description = "IAM OIDC Provider ARN for IRSA"
  value       = module.eks.oidc_provider_arn
}

output "configure_kubectl" {
  description = "Command to configure local kubeconfig"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "rds_endpoint" {
  description = "Amazon RDS PostgreSQL endpoint (host:port)"
  value       = module.data.rds_endpoint
}

output "rds_address" {
  description = "Amazon RDS PostgreSQL hostname (use for <RDS_ENDPOINT> in K8s secrets)"
  value       = module.data.rds_address
}

output "efs_file_system_id" {
  description = "Shared Amazon EFS ID (use for volumeHandle in payops/k8s/efs-storage.yml)"
  value       = module.data.efs_file_system_id
}

output "vpc_id" {
  description = "PayOps VPC ID"
  value       = module.vpc.vpc_id
}

output "aws_lbc_role_arn" {
  description = "IRSA Role ARN for AWS Load Balancer Controller"
  value       = module.eks.aws_lbc_role_arn
}

output "efs_csi_role_arn" {
  description = "IRSA Role ARN for AWS EFS CSI Driver"
  value       = module.eks.efs_csi_role_arn
}
