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
  vpc_id       = module.vpc.vpc_id
  vpc_cidr     = var.vpc_cidr
}

module "data" {
  source = "./modules/data"

  project_name       = var.project_name
  environment        = local.env
  subnet_ids         = module.vpc.public_subnet_ids
  db_subnet_group    = module.vpc.db_subnet_group_name
  rds_sg_id          = module.security.rds_sg_id
  efs_sg_id          = module.security.efs_sg_id
  db_name            = var.db_name
  db_username        = var.db_username
  db_password        = var.db_password
  db_instance_class  = var.db_instance_class
  log_retention_days = var.log_retention_days
}

module "eks" {
  source = "./modules/eks"

  project_name          = var.project_name
  environment           = local.env
  aws_region            = var.aws_region
  cluster_name          = local.cluster_name
  kubernetes_version    = var.kubernetes_version
  aws_lbc_chart_version = var.aws_lbc_chart_version
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = module.vpc.public_subnet_ids
  eks_cluster_role_arn  = module.security.eks_cluster_role_arn
  eks_node_role_arn     = module.security.eks_node_role_arn
  rds_sg_id             = module.security.rds_sg_id
  efs_sg_id             = module.security.efs_sg_id
  node_instance_types   = var.node_instance_types
  node_capacity_type    = var.node_capacity_type
  node_desired_size     = var.node_desired_size
  node_min_size         = var.node_min_size
  node_max_size         = var.node_max_size
  enable_aws_lbc_helm   = var.enable_aws_lbc_helm
}
