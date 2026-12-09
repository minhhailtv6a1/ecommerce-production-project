resource "aws_ecs_cluster" "main" {
  name = var.project_name

  setting {
    name  = "containerInsights"
    value = "disabled"
  }
}

# ── Backend Task Definition & Service ─────────────────────────────────────────

resource "aws_ecs_task_definition" "backend" {
  family                   = "${var.project_name}-backend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "2048"
  memory                   = "8192"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # No logConfiguration: CloudWatch logging intentionally disabled per project requirements
  container_definitions = jsonencode([
    {
      name      = "backend"
      image     = "${aws_ecr_repository.backend.repository_url}:${var.image_tag}"
      essential = true

      portMappings = [
        {
          containerPort = 8000
          hostPort      = 8000
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "APP_ENV", value = "production" },
        { name = "API_PREFIX", value = "/api/v1" },
        {
          name = "CORS_ORIGINS"
          value = jsonencode(
            local.enable_https
            ? ["https://${var.domain_name}", "http://${aws_lb.main.dns_name}"]
            : ["http://${aws_lb.main.dns_name}"]
          )
        },
        { name = "CLASSIFIER_ARTIFACT_ROOT", value = "artifacts/classifiers" },
        { name = "CLASSIFIER_DEVICE", value = "cpu" },
        { name = "CLASSIFIER_DEFAULT_MODEL", value = "none" },
        { name = "CLASSIFIER_TOP_K", value = "5" },
        { name = "CLASSIFIER_MAX_TOP_K", value = "10" },
        { name = "CLASSIFIER_MAX_CONCURRENCY", value = "1" },
        { name = "CLIP_MODEL_NAME", value = "ViT-B-32" },
        { name = "CLIP_PRETRAINED", value = "openai" },
        { name = "CLIP_DEVICE", value = "cpu" },
        { name = "CLIP_CACHE_DIR", value = "/app/artifacts/clip-cache" },
        { name = "IMAGE_SEARCH_DEFAULT_LIMIT", value = "50" },
        { name = "IMAGE_SEARCH_MAX_LIMIT", value = "50" },
        { name = "IMAGE_SEARCH_TOP_K", value = "50" },
        { name = "SUPABASE_DB_HOST", value = var.supabase_db_host },
        { name = "SUPABASE_DB_PORT", value = tostring(var.supabase_db_port) },
        { name = "SUPABASE_DB_NAME", value = var.supabase_db_name },
        { name = "SUPABASE_DB_USER", value = var.supabase_db_user },
        { name = "SUPABASE_DB_SSL_MODE", value = var.supabase_db_ssl_mode },
        { name = "SUPABASE_URL", value = var.supabase_url },
        { name = "SUPABASE_STORAGE_BUCKET", value = var.supabase_storage_bucket },
        { name = "SUPABASE_STORAGE_BUCKET_PUBLIC", value = tostring(var.supabase_storage_bucket_public) },
        { name = "PINECONE_INDEX_NAME", value = var.pinecone_index_name },
        { name = "PINECONE_NAMESPACE", value = var.pinecone_namespace },
        { name = "PINECONE_VECTOR_FIELD", value = var.pinecone_vector_field },
        { name = "PINECONE_DIMENSION", value = tostring(var.pinecone_dimension) },
        { name = "PINECONE_METRIC", value = var.pinecone_metric },
        { name = "PINECONE_CLOUD", value = var.pinecone_cloud },
        { name = "PINECONE_REGION", value = var.pinecone_region },
        { name = "JWT_ALGORITHM", value = var.jwt_algorithm },
        { name = "JWT_ACCESS_TOKEN_EXPIRE_MINUTES", value = tostring(var.jwt_access_token_expire_minutes) },
        { name = "JWT_ISSUER", value = var.jwt_issuer },
        { name = "JWT_AUDIENCE", value = var.jwt_audience }
      ]

      secrets = [
        {
          name      = "SUPABASE_DB_PASSWORD"
          valueFrom = "${aws_secretsmanager_secret.backend.arn}:SUPABASE_DB_PASSWORD::"
        },
        {
          name      = "SUPABASE_SECRET_KEY"
          valueFrom = "${aws_secretsmanager_secret.backend.arn}:SUPABASE_SECRET_KEY::"
        },
        {
          name      = "PINECONE_API_KEY"
          valueFrom = "${aws_secretsmanager_secret.backend.arn}:PINECONE_API_KEY::"
        },
        {
          name      = "JWT_SECRET"
          valueFrom = "${aws_secretsmanager_secret.backend.arn}:JWT_SECRET::"
        }
      ]
    }
  ])
}

resource "aws_ecs_service" "backend" {
  name                               = "${var.project_name}-backend"
  cluster                            = aws_ecs_cluster.main.id
  task_definition                    = aws_ecs_task_definition.backend.arn
  desired_count                      = var.backend_desired_count
  launch_type                        = "FARGATE"
  health_check_grace_period_seconds  = 120
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  network_configuration {
    subnets          = aws_subnet.public[*].id
    security_groups  = [aws_security_group.backend.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.backend.arn
    container_name   = "backend"
    container_port   = 8000
  }

  depends_on = [
    aws_lb_listener.http,
    aws_lb_listener_rule.backend_api,
    aws_lb_listener_rule.backend_api_https,
    aws_iam_role_policy.ecs_read_backend_secret,
    aws_secretsmanager_secret_version.backend
  ]
}

# ── Frontend Task Definition & Service ────────────────────────────────────────

resource "aws_ecs_task_definition" "frontend" {
  family                   = "${var.project_name}-frontend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # No logConfiguration: CloudWatch logging intentionally disabled per project requirements
  container_definitions = jsonencode([
    {
      name      = "frontend"
      image     = "${aws_ecr_repository.frontend.repository_url}:${var.image_tag}"
      essential = true

      portMappings = [
        {
          containerPort = 3000
          hostPort      = 3000
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "PORT", value = "3000" },
        { name = "HOSTNAME", value = "0.0.0.0" }
      ]
    }
  ])
}

resource "aws_ecs_service" "frontend" {
  name                               = "${var.project_name}-frontend"
  cluster                            = aws_ecs_cluster.main.id
  task_definition                    = aws_ecs_task_definition.frontend.arn
  desired_count                      = var.frontend_desired_count
  launch_type                        = "FARGATE"
  health_check_grace_period_seconds  = 30
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  network_configuration {
    subnets          = aws_subnet.public[*].id
    security_groups  = [aws_security_group.frontend.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend.arn
    container_name   = "frontend"
    container_port   = 3000
  }

  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy_attachment.ecs_task_execution_managed
  ]
}
