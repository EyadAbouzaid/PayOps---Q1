output "cluster_name" {
  value = aws_ecs_cluster.payops.name
}

output "alb_dns_name" {
  value = aws_lb.payops.dns_name
}

output "alb_arn" {
  value = aws_lb.payops.arn
}

output "target_group_arns" {
  value = {
    payops_tg       = aws_lb_target_group.payops_tg.arn
    b2b_frontend_tg = aws_lb_target_group.b2b_frontend_tg.arn
    b2c_gateway_tg  = aws_lb_target_group.b2c_gateway_tg.arn
    b2c_web_tg      = aws_lb_target_group.b2c_web_tg.arn
  }
}
