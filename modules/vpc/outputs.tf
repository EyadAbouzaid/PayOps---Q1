output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "db_subnet_group_name" {
  value = aws_db_subnet_group.this.name
}

output "cloud_map_namespace_id" {
  value = aws_service_discovery_private_dns_namespace.internal.id
}

output "cloud_map_namespace_name" {
  value = aws_service_discovery_private_dns_namespace.internal.name
}
