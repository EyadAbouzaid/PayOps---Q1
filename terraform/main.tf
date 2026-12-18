locals {
  env          = terraform.workspace == "default" ? var.environment : terraform.workspace
  cluster_name = "${var.project_name}-${local.env}-eks"
}

module "vpc" {
  source = "./modules/vpc"

  project_name        = var.project_name
  environment         = local.env
  cluster_name        = local.cluster_name
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
  availability_zones  = var.availability_zones
}

module "security" {
  source = "./modules/security"

  project_name = var.project_name
  environment  = local.env
}

module "ecr" {
  source = "./modules/ecr"

  repository_names = var.ecr_repositories
  force_delete     = var.ecr_force_delete
}

module "eks" {
  source = "./modules/eks"

  project_name                = var.project_name
  environment                 = local.env
  aws_region                  = var.aws_region
  cluster_name                = local.cluster_name
  kubernetes_version          = var.kubernetes_version
  subnet_ids                  = module.vpc.public_subnet_ids
  eks_cluster_role_arn        = module.security.eks_cluster_role_arn
  eks_node_role_arn           = module.security.eks_node_role_arn
  node_instance_types         = var.node_instance_types
  node_capacity_type          = var.node_capacity_type
  node_desired_size           = var.node_desired_size
  node_min_size               = var.node_min_size
  node_max_size               = var.node_max_size
  log_retention_days          = var.log_retention_days
  enable_ingress_nginx        = var.enable_ingress_nginx
  ingress_nginx_chart_version = var.ingress_nginx_chart_version
  enable_argocd               = var.enable_argocd
  argocd_chart_version        = var.argocd_chart_version
  argocd_service_type         = var.argocd_service_type
  enable_eso_irsa             = var.enable_eso_irsa
  eso_secret_prefixes         = var.eso_secret_prefixes
}

module "storage" {
  count  = var.enable_s3_invoices ? 1 : 0
  source = "./modules/storage"

  project_name                  = var.project_name
  environment                   = local.env
  cluster_name                  = local.cluster_name
  oidc_provider_arn             = module.eks.oidc_provider_arn
  oidc_provider_url             = module.eks.oidc_provider_url
  b2b_namespace                 = var.b2b_namespace
  invoices_service_account_name = var.invoices_service_account_name
  force_destroy                 = var.invoices_bucket_force_destroy
}
