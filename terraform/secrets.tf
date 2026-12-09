resource "aws_secretsmanager_secret" "backend" {
  name                    = "${var.project_name}/backend"
  description             = "Backend runtime secrets for ${var.project_name}"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "backend" {
  secret_id = aws_secretsmanager_secret.backend.id
  secret_string = jsonencode({
    SUPABASE_DB_PASSWORD = var.supabase_db_password
    SUPABASE_SECRET_KEY  = var.supabase_secret_key
    PINECONE_API_KEY     = var.pinecone_api_key
    JWT_SECRET           = var.jwt_secret
  })
}
