output "app_url" {
  description = "Public URL of the storefront (HTTPS custom domain if configured, else ALB HTTP)"
  value       = local.enable_https ? "https://${var.domain_name}" : "http://${aws_lb.main.dns_name}"
}

output "api_health_url" {
  description = "Backend health check endpoint"
  value       = local.enable_https ? "https://${var.domain_name}/api/v1/health" : "http://${aws_lb.main.dns_name}/api/v1/health"
}

output "route53_name_servers" {
  description = "Route 53 Name Servers to set at your domain registrar (when create_route53_zone = true)"
  value       = local.enable_https && var.create_route53_zone ? aws_route53_zone.main[0].name_servers : []
}

output "alb_dns_name" {
  description = "ALB DNS name"
  value       = aws_lb.main.dns_name
}

output "ecr_backend_repository_url" {
  description = "ECR repository URL for backend image"
  value       = aws_ecr_repository.backend.repository_url
}

output "ecr_frontend_repository_url" {
  description = "ECR repository URL for frontend image"
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecs_cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.main.name
}

output "ecs_backend_service_name" {
  description = "ECS backend service name"
  value       = aws_ecs_service.backend.name
}

output "ecs_frontend_service_name" {
  description = "ECS frontend service name"
  value       = aws_ecs_service.frontend.name
}

output "backend_secret_arn" {
  description = "Secrets Manager ARN for backend secrets"
  value       = aws_secretsmanager_secret.backend.arn
}
