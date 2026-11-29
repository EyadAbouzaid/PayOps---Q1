aws_region          = "eu-north-1"
project_name        = "payops"
environment         = "dev"
vpc_cidr            = "10.1.0.0/16"
public_subnet_cidrs = ["10.1.1.0/24", "10.1.2.0/24"]
availability_zones  = ["eu-north-1a", "eu-north-1b"]

kubernetes_version    = "1.36"
aws_lbc_chart_version = "3.7.0"
node_instance_types   = ["t3.medium"]
node_capacity_type    = "SPOT"
node_desired_size     = 2
node_min_size         = 1
node_max_size         = 3

ecr_repository_url = "950219439587.dkr.ecr.eu-north-1.amazonaws.com/payops"

db_name           = "payops"
db_username       = "payops"
db_password       = "REPLACE_WITH_DEV_PASSWORD"
db_instance_class = "db.t4g.micro"

log_retention_days  = 7
enable_aws_lbc_helm = true
