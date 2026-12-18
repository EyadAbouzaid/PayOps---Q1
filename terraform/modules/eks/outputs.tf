output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  value = aws_eks_cluster.this.certificate_authority[0].data
}

output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.eks.arn
}

output "oidc_provider_url" {
  value = local.oidc_provider_url
}

output "ebs_csi_role_arn" {
  value = aws_iam_role.ebs_csi.arn
}

output "default_storage_class_name" {
  value = kubernetes_storage_class_v1.gp3.metadata[0].name
}

output "eso_irsa_role_arn" {
  value = var.enable_eso_irsa ? aws_iam_role.eso[0].arn : null
}
