locals {
  env = terraform.workspace == "default" ? var.environment : terraform.workspace
}

module "vpc" {
  source = "./modules/vpc"

  project_name        = var.project_name
  environment         = local.env
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
  availability_zones  = var.availability_zones
}

module "security" {
  source = "./modules/security"

  project_name = var.project_name
  environment  = local.env
  vpc_id       = module.vpc.vpc_id
}

module "data" {
  source = "./modules/data"

  project_name       = var.project_name
  environment        = local.env
  subnet_ids         = module.vpc.public_subnet_ids
  db_subnet_group    = module.vpc.db_subnet_group_name
  rds_sg_id          = module.security.rds_sg_id
  ecs_sg_id          = module.security.ecs_sg_id
  db_name            = var.db_name
  db_username        = var.db_username
  db_password        = var.db_password
  db_instance_class  = var.db_instance_class
  log_retention_days = var.log_retention_days
}

module "ecs" {
  source = "./modules/ecs"

  project_name               = var.project_name
  environment                = local.env
  aws_region                 = var.aws_region
  vpc_id                     = module.vpc.vpc_id
  public_subnet_ids          = module.vpc.public_subnet_ids
  alb_sg_id                  = module.security.alb_sg_id
  ecs_sg_id                  = module.security.ecs_sg_id
  ecs_task_execution_role    = module.security.ecs_task_execution_role_arn
  ecs_task_role              = module.security.ecs_task_role_arn
  cloud_map_namespace_id     = module.vpc.cloud_map_namespace_id
  cloud_map_namespace_name   = module.vpc.cloud_map_namespace_name
  ecr_repository_url         = var.ecr_repository_url
  log_group_name             = module.data.log_group_name
  db_host                    = module.data.rds_address
  db_port                    = module.data.rds_port
  db_name                    = var.db_name
  db_username                = var.db_username
  db_password                = var.db_password
  efs_file_system_id         = module.data.efs_file_system_id
  efs_mount_target_ids       = module.data.efs_mount_target_ids
  payops_api_key             = var.payops_api_key
  gateway_webhook_secret     = var.gateway_webhook_secret
  commerce_service_token     = var.commerce_service_token
  identity_service_token     = var.identity_service_token
  desired_count              = var.desired_count
}
