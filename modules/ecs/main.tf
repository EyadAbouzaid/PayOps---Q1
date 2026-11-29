locals {
  alb_base_url = "http://${aws_lb.payops.dns_name}"
  redis_url    = "redis://redis.${var.cloud_map_namespace_name}:6379"
  database_url = "postgresql://${var.db_username}:${var.db_password}@${var.db_host}:${var.db_port}/${var.db_name}?sslmode=no-verify"

  # Cloud Map internal service names (7 services)
  discovery_services = toset([
    "redis",
    "b2b-mock-psp",
    "payops-backend",
    "b2c-identity",
    "b2c-gateway",
    "b2c-commerce",
    "b2c-web"
  ])
}

# =============================================================================
# ECS CLUSTER
# =============================================================================

resource "aws_ecs_cluster" "payops" {
  name = "${var.project_name}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# =============================================================================
# CLOUD MAP SERVICE DISCOVERY (.internal)
# =============================================================================

resource "aws_service_discovery_service" "services" {
  for_each = local.discovery_services
  name     = each.key

  dns_config {
    namespace_id = var.cloud_map_namespace_id
    dns_records {
      ttl  = 10
      type = "A"
    }
    routing_policy = "MULTIVALUE"
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

# =============================================================================
# APPLICATION LOAD BALANCER & TARGET GROUPS
# =============================================================================

resource "aws_lb" "payops" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.alb_sg_id]
  subnets            = var.public_subnet_ids
}

resource "aws_lb_target_group" "payops_tg" {
  name        = "payops-tg"
  port        = 3000
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }
}

resource "aws_lb_target_group" "b2b_frontend_tg" {
  name        = "b2b-frontend-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }
}

resource "aws_lb_target_group" "b2c_gateway_tg" {
  name        = "b2c-gateway-tg"
  port        = 3010
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }
}

resource "aws_lb_target_group" "b2c_web_tg" {
  name        = "b2c-web-tg"
  port        = 3000
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200-399"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.payops.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.payops_tg.arn
  }
}

# =============================================================================
# ALB PATH-BASED ROUTING RULES (P10, P20, P28, P29, P30, P31, P40)
# =============================================================================

# P10: B2B PayOps Backend API
resource "aws_lb_listener_rule" "p10_payops_api" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.payops_tg.arn
  }

  condition {
    path_pattern {
      values = ["/payops/api/*"]
    }
  }
}

# P20: B2B PayOps Control Center SPA
resource "aws_lb_listener_rule" "p20_payops_frontend" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.b2b_frontend_tg.arn
  }

  condition {
    path_pattern {
      values = ["/payops/*"]
    }
  }
}

# P28: HostedCheckout.jsx API calls (above P30 so b2c-gateway does not hijack)
resource "aws_lb_listener_rule" "p28_hosted_checkout_api" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 28

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.payops_tg.arn
  }

  condition {
    path_pattern {
      values = ["/api/payments/checkout/*"]
    }
  }
}

# P29: B2C storefront post-payment return pages (above P31 /checkout/*)
resource "aws_lb_listener_rule" "p29_checkout_return" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 29

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.b2c_web_tg.arn
  }

  condition {
    path_pattern {
      values = ["/checkout/success*", "/checkout/cancel*"]
    }
  }
}

# P30: Legacy B2C Gateway routes (AWS max 5 path patterns per rule)
resource "aws_lb_listener_rule" "p30_b2c_gateway" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 30

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.b2c_gateway_tg.arn
  }

  condition {
    path_pattern {
      values = [
        "/pay/*",
        "/api/payments*",
        "/api/webhooks/endpoints*",
        "/api/webhooks/deliveries*",
        "/api/webhooks/test*"
      ]
    }
  }
}

# P31: Redirect /checkout/<uuid> to /payops/checkout/<uuid> (preserves #secret hash)
resource "aws_lb_listener_rule" "p31_checkout_redirect" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 31

  action {
    type = "redirect"
    redirect {
      path        = "/payops#{path}"
      query       = "#{query}"
      status_code = "HTTP_302"
    }
  }

  condition {
    path_pattern {
      values = ["/checkout/*"]
    }
  }
}

# P40: Catch-all for B2C Next.js Storefront & B2C API routes (/api/customer/*, /api/invoice, /api/webhooks/payops)
resource "aws_lb_listener_rule" "p40_b2c_web" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 40

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.b2c_web_tg.arn
  }

  condition {
    path_pattern {
      values = ["/*"]
    }
  }
}

# =============================================================================
# 1. REDIS (Shared Cache & Job Queue)
# =============================================================================

resource "aws_ecs_task_definition" "redis" {
  family                   = "redis-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "redis"
    image     = "redis:7-alpine"
    essential = true
    portMappings = [{
      containerPort = 6379
      protocol      = "tcp"
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "redis"
      }
    }
  }])
}

resource "aws_ecs_service" "redis" {
  name            = "redis"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.redis.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["redis"].arn
  }
}

# =============================================================================
# 2. B2B MOCK PSP (Stripe & Paymo Simulator on Port 4001)
# =============================================================================

resource "aws_ecs_task_definition" "b2b_mock_psp" {
  family                   = "b2b-mock-psp-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2b-mock-psp"
    image     = "${var.ecr_repository_url}:b2b-mock-psp"
    essential = true
    portMappings = [{
      containerPort = 4001
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "4001" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2b-mock-psp"
      }
    }
  }])
}

resource "aws_ecs_service" "b2b_mock_psp" {
  name            = "b2b-mock-psp"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2b_mock_psp.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["b2b-mock-psp"].arn
  }
}

# =============================================================================
# 3. PAYOPS SERVICE (B2B Backend API + EFS Mount for Invoices)
# =============================================================================

resource "aws_ecs_task_definition" "payops_service" {
  family                   = "payops-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = var.ecs_task_execution_role
  task_role_arn            = var.ecs_task_role

  volume {
    name = "invoices-efs"
    efs_volume_configuration {
      file_system_id     = var.efs_file_system_id
      root_directory     = "/"
      transit_encryption = "ENABLED"
    }
  }

  container_definitions = jsonencode([{
    name      = "payops-app"
    image     = "${var.ecr_repository_url}:b2b-backend"
    essential = true
    portMappings = [{
      containerPort = 3000
      protocol      = "tcp"
    }]
    mountPoints = [{
      sourceVolume  = "invoices-efs"
      containerPath = "/app/storage/invoices"
      readOnly      = false
    }]
    environment = [
      { name = "NODE_ENV", value = "production" },
      { name = "PORT", value = "3000" },
      { name = "DB_HOST", value = var.db_host },
      { name = "DB_PORT", value = tostring(var.db_port) },
      { name = "DB_USER", value = var.db_username },
      { name = "DB_PASSWORD", value = var.db_password },
      { name = "DB_NAME", value = var.db_name },
      { name = "REDIS_URL", value = local.redis_url },
      { name = "MOCK_STRIPE_URL", value = "http://b2b-mock-psp.${var.cloud_map_namespace_name}:4001" },
      { name = "MOCK_PAYMO_URL", value = "http://b2b-mock-psp.${var.cloud_map_namespace_name}:4001" },
      { name = "CHECKOUT_ALLOWED_ORIGINS", value = local.alb_base_url }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

resource "aws_ecs_service" "payops_service" {
  name            = "payops-service"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.payops_service.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.payops_tg.arn
    container_name   = "payops-app"
    container_port   = 3000
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["payops-backend"].arn
  }

  depends_on = [aws_lb_listener.http]
}

# =============================================================================
# 4. B2B WORKER (Webhooks Delivery & PDF Invoice Generation + EFS Mount)
# =============================================================================

resource "aws_ecs_task_definition" "b2b_worker" {
  family                   = "b2b-worker-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role
  task_role_arn            = var.ecs_task_role

  volume {
    name = "invoices-efs"
    efs_volume_configuration {
      file_system_id     = var.efs_file_system_id
      root_directory     = "/"
      transit_encryption = "ENABLED"
    }
  }

  container_definitions = jsonencode([{
    name      = "b2b-worker"
    image     = "${var.ecr_repository_url}:b2b-worker"
    essential = true
    mountPoints = [{
      sourceVolume  = "invoices-efs"
      containerPath = "/app/storage/invoices"
      readOnly      = false
    }]
    environment = [
      { name = "NODE_ENV", value = "production" },
      { name = "DB_HOST", value = var.db_host },
      { name = "DB_PORT", value = tostring(var.db_port) },
      { name = "DB_USER", value = var.db_username },
      { name = "DB_PASSWORD", value = var.db_password },
      { name = "DB_NAME", value = var.db_name },
      { name = "REDIS_URL", value = local.redis_url },
      { name = "MOCK_STRIPE_URL", value = "http://b2b-mock-psp.${var.cloud_map_namespace_name}:4001" },
      { name = "MOCK_PAYMO_URL", value = "http://b2b-mock-psp.${var.cloud_map_namespace_name}:4001" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2b-worker"
      }
    }
  }])
}

resource "aws_ecs_service" "b2b_worker" {
  name            = "b2b-worker"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2b_worker.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }
}

# =============================================================================
# 5. B2B FRONTEND (PayOps Control Center React/Vite SPA under /payops/)
# =============================================================================

resource "aws_ecs_task_definition" "b2b_frontend" {
  family                   = "b2b-frontend-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2b-frontend"
    image     = "${var.ecr_repository_url}:b2b-frontend"
    essential = true
    portMappings = [{
      containerPort = 80
      protocol      = "tcp"
    }]
    environment = [
      { name = "BACKEND_HOST", value = "payops-backend.${var.cloud_map_namespace_name}" },
      { name = "BACKEND_PORT", value = "3000" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2b-frontend"
      }
    }
  }])
}

resource "aws_ecs_service" "b2b_frontend" {
  name            = "b2b-frontend"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2b_frontend.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.b2b_frontend_tg.arn
    container_name   = "b2b-frontend"
    container_port   = 80
  }

  depends_on = [aws_lb_listener.http]
}

# =============================================================================
# 6. B2C IDENTITY (Customer Auth Service on Port 3200)
# =============================================================================

resource "aws_ecs_task_definition" "b2c_identity" {
  family                   = "b2c-identity-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2c-identity"
    image     = "${var.ecr_repository_url}:b2c-identity"
    essential = true
    portMappings = [{
      containerPort = 3200
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "3200" },
      { name = "DATABASE_URL", value = local.database_url },
      { name = "IDENTITY_SERVICE_TOKEN", value = var.identity_service_token }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2c-identity"
      }
    }
  }])
}

resource "aws_ecs_service" "b2c_identity" {
  name            = "b2c-identity"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2c_identity.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["b2c-identity"].arn
  }
}

# =============================================================================
# 7. B2C GATEWAY (Standalone Gateway Service on Port 3010)
# =============================================================================

resource "aws_ecs_task_definition" "b2c_gateway" {
  family                   = "b2c-gateway-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2c-gateway"
    image     = "${var.ecr_repository_url}:b2c-gateway"
    essential = true
    portMappings = [{
      containerPort = 3010
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "3010" },
      { name = "DATABASE_URL", value = local.database_url },
      { name = "GATEWAY_WEBHOOK_TARGET", value = "http://b2c-web.${var.cloud_map_namespace_name}:3000/api/webhooks/payops" },
      { name = "GATEWAY_WEBHOOK_SECRET", value = var.gateway_webhook_secret }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2c-gateway"
      }
    }
  }])
}

resource "aws_ecs_service" "b2c_gateway" {
  name            = "b2c-gateway"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2c_gateway.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.b2c_gateway_tg.arn
    container_name   = "b2c-gateway"
    container_port   = 3010
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["b2c-gateway"].arn
  }

  depends_on = [aws_lb_listener.http]
}

# =============================================================================
# 8. B2C COMMERCE (Orders & Checkout -> Wired to B2B PayOps + HMAC Webhook)
# =============================================================================

resource "aws_ecs_task_definition" "b2c_commerce" {
  family                   = "b2c-commerce-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2c-commerce"
    image     = "${var.ecr_repository_url}:b2c-commerce"
    essential = true
    portMappings = [{
      containerPort = 3000
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "3000" },
      { name = "DATABASE_URL", value = local.database_url },
      { name = "NEXT_PUBLIC_APP_URL", value = local.alb_base_url },
      { name = "GATEWAY_URL", value = "http://payops-backend.${var.cloud_map_namespace_name}:3000" },
      { name = "GATEWAY_PUBLIC_URL", value = "${local.alb_base_url}/payops" },
      { name = "GATEWAY_API_KEY", value = var.payops_api_key },
      { name = "GATEWAY_WEBHOOK_SECRET", value = var.gateway_webhook_secret },
      { name = "IDENTITY_URL", value = "http://b2c-identity.${var.cloud_map_namespace_name}:3200" },
      { name = "IDENTITY_SERVICE_TOKEN", value = var.identity_service_token },
      { name = "COMMERCE_SERVICE_TOKEN", value = var.commerce_service_token }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2c-commerce"
      }
    }
  }])
}

resource "aws_ecs_service" "b2c_commerce" {
  name            = "b2c-commerce"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2c_commerce.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["b2c-commerce"].arn
  }
}

# =============================================================================
# 9. B2C WEB (Next.js Storefront -> Wired to B2B PayOps for PDF Invoices)
# =============================================================================

resource "aws_ecs_task_definition" "b2c_web" {
  family                   = "b2c-web-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2c-web"
    image     = "${var.ecr_repository_url}:b2c-web"
    essential = true
    portMappings = [{
      containerPort = 3000
      protocol      = "tcp"
    }]
    environment = [
      { name = "PORT", value = "3000" },
      { name = "NEXT_PUBLIC_APP_URL", value = local.alb_base_url },
      { name = "COMMERCE_URL", value = "http://b2c-commerce.${var.cloud_map_namespace_name}:3000" },
      { name = "COMMERCE_SERVICE_TOKEN", value = var.commerce_service_token },
      { name = "PAYOPS_URL", value = "http://payops-backend.${var.cloud_map_namespace_name}:3000" },
      { name = "PAYOPS_API_KEY", value = var.payops_api_key },
      { name = "PAYOPS_PUBLIC_URL", value = "${local.alb_base_url}/payops" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2c-web"
      }
    }
  }])
}

resource "aws_ecs_service" "b2c_web" {
  name            = "b2c-web"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2c_web.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.b2c_web_tg.arn
    container_name   = "b2c-web"
    container_port   = 3000
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["b2c-web"].arn
  }

  depends_on = [aws_lb_listener.http]
}

# =============================================================================
# 10. B2C WORKER (Reconciliation & Background Tasks)
# =============================================================================

resource "aws_ecs_task_definition" "b2c_worker" {
  family                   = "b2c-worker-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.ecs_task_execution_role

  container_definitions = jsonencode([{
    name      = "b2c-worker"
    image     = "${var.ecr_repository_url}:b2c-worker"
    essential = true
    environment = [
      { name = "DATABASE_URL", value = local.database_url },
      { name = "REDIS_URL", value = local.redis_url },
      { name = "COMMERCE_URL", value = "http://b2c-commerce.${var.cloud_map_namespace_name}:3000" },
      { name = "GATEWAY_URL", value = "http://payops-backend.${var.cloud_map_namespace_name}:3000" },
      { name = "GATEWAY_API_KEY", value = var.payops_api_key }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = var.log_group_name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "b2c-worker"
      }
    }
  }])
}

resource "aws_ecs_service" "b2c_worker" {
  name            = "b2c-worker"
  cluster         = aws_ecs_cluster.payops.id
  task_definition = aws_ecs_task_definition.b2c_worker.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true
  }
}
