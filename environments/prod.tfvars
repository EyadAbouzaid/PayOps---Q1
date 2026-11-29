aws_region         = "eu-north-1"
project_name       = "payops"
environment        = "prod"
vpc_cidr           = "10.0.0.0/16"
public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]
availability_zones = ["eu-north-1a", "eu-north-1b"]
ecr_repository_url = "950219439587.dkr.ecr.eu-north-1.amazonaws.com/payops"

db_name           = "payops"
db_username       = "payops"
db_password       = "REPLACE_WITH_SECURE_PROD_PASSWORD"
db_instance_class = "db.t4g.micro"

log_retention_days = 14
desired_count      = 1

# Override sensitive tokens via TF_VAR_* in CI/CD or local env
payops_api_key         = "sk_test_demo_000000000000000000000000"
gateway_webhook_secret = "whsec_test_e43c00a11cdc56f09da763b43809f00d8b13"
commerce_service_token = "REPLACE_WITH_COMMERCE_SERVICE_TOKEN"
identity_service_token = "REPLACE_WITH_IDENTITY_SERVICE_TOKEN"
