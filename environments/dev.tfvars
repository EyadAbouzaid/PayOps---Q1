aws_region         = "eu-north-1"
project_name       = "payops"
environment        = "dev"
vpc_cidr           = "10.1.0.0/16"
public_subnet_cidrs = ["10.1.1.0/24", "10.1.2.0/24"]
availability_zones = ["eu-north-1a", "eu-north-1b"]
ecr_repository_url = "950219439587.dkr.ecr.eu-north-1.amazonaws.com/payops"

db_name           = "payops"
db_username       = "payops"
db_password       = "REPLACE_WITH_DEV_PASSWORD"
db_instance_class = "db.t4g.micro"

log_retention_days = 7
desired_count      = 1

payops_api_key         = "sk_test_demo_000000000000000000000000"
gateway_webhook_secret = "whsec_test_dev_secret_replace_me"
commerce_service_token = "dev-commerce-service-token"
identity_service_token = "dev-identity-service-token"
