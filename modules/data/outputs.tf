output "log_group_name" {
  value = aws_cloudwatch_log_group.ecs.name
}

output "rds_endpoint" {
  value = aws_db_instance.postgres.endpoint
}

output "rds_address" {
  value = aws_db_instance.postgres.address
}

output "rds_port" {
  value = aws_db_instance.postgres.port
}

output "efs_file_system_id" {
  value = aws_efs_file_system.invoices.id
}

output "efs_mount_target_ids" {
  value = aws_efs_mount_target.invoices[*].id
}
