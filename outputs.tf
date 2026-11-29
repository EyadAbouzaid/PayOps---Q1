output "alb_dns_name" {
  description = "Public DNS name of the PayOps Application Load Balancer"
  value       = module.ecs.alb_dns_name
}

output "storefront_url" {
  description = "B2C E-Commerce Storefront URL"
  value       = "http://${module.ecs.alb_dns_name}/"
}

output "control_center_url" {
  description = "B2B PayOps Control Center URL"
  value       = "http://${module.ecs.alb_dns_name}/payops/"
}

output "ecs_cluster_name" {
  description = "ECS Fargate cluster name"
  value       = module.ecs.cluster_name
}

output "rds_endpoint" {
  description = "Amazon RDS PostgreSQL endpoint"
  value       = module.data.rds_endpoint
}

output "efs_file_system_id" {
  description = "Shared Amazon EFS ID mounted at /app/storage/invoices"
  value       = module.data.efs_file_system_id
}

output "cloud_map_namespace" {
  description = "Private Cloud Map DNS namespace"
  value       = module.vpc.cloud_map_namespace_name
}
