resource "aws_cloudwatch_log_group" "eks" {
  name              = "/eks/${var.project_name}-${var.environment}"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-eks-logs"
  }
}

resource "aws_db_instance" "postgres" {
  identifier             = "${var.project_name}-${var.environment}-db"
  engine                 = "postgres"
  engine_version         = "16.4"
  instance_class         = var.db_instance_class
  allocated_storage      = 20
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = var.db_name
  username               = var.db_username
  password               = var.db_password
  port                   = 5432
  db_subnet_group_name   = var.db_subnet_group
  vpc_security_group_ids = [var.rds_sg_id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  deletion_protection    = false

  tags = {
    Name = "${var.project_name}-db"
  }
}

resource "aws_efs_file_system" "invoices" {
  creation_token = "${var.project_name}-${var.environment}-invoices-efs"
  encrypted      = true

  tags = {
    Name = "${var.project_name}-invoices-efs"
  }
}

resource "aws_efs_mount_target" "invoices" {
  count           = length(var.subnet_ids)
  file_system_id  = aws_efs_file_system.invoices.id
  subnet_id       = var.subnet_ids[count.index]
  security_groups = [var.efs_sg_id]
}
