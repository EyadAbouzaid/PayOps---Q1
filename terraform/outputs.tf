output "eks_cluster_name" {
  description = "Amazon EKS cluster name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Amazon EKS API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "ecr_repository_urls" {
  description = "Map of ECR repository names to their full URLs for Jenkins CI and GitOps manifests"
  value       = module.ecr.repository_urls
}

output "default_storage_class" {
  description = "Default EBS StorageClass configured in EKS for StatefulSets and PVCs without storageClassName"
  value       = module.eks.default_storage_class_name
}

output "verified_namespaces" {
  description = "Target Kubernetes namespaces aligned with the GitOps manifests"
  value = {
    b2b = var.b2b_namespace
    b2c = var.b2c_namespace
  }
}

output "invoices_s3_bucket_name" {
  description = "S3 Bucket name for PayOps PDF invoices (null when enable_s3_invoices = false)"
  value       = var.enable_s3_invoices ? module.storage[0].invoices_bucket_name : null
}

output "invoices_irsa_role_arn" {
  description = "IRSA Role ARN for S3 invoices (null when enable_s3_invoices = false)"
  value       = var.enable_s3_invoices ? module.storage[0].invoices_irsa_role_arn : null
}

output "eso_irsa_role_arn" {
  description = "IRSA Role ARN for the External Secrets Operator (null when enable_eso_irsa = false)"
  value       = module.eks.eso_irsa_role_arn
}

output "configure_kubectl" {
  description = "Command to configure local kubeconfig"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "get_nginx_ingress_host" {
  description = "Command to retrieve the public AWS LoadBalancer hostname for NGINX Ingress"
  value       = "kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
}

output "get_argocd_initial_password" {
  description = "Command to retrieve the initial Argo CD admin password"
  value       = "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo"
}

output "argocd_port_forward" {
  description = "Command to access the Argo CD UI locally at https://localhost:8080"
  value       = "kubectl port-forward svc/argocd-server -n argocd 8080:443"
}
