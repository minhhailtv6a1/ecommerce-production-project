variable "aws_region" {
  description = "AWS region (eu-west-1 matches Supabase pooler region)"
  type        = string
  default     = "eu-west-1"
}

variable "aws_profile" {
  description = "AWS CLI profile name (leave empty to use AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY env vars)"
  type        = string
  default     = "ecommerce"
}

variable "project_name" {
  description = "Prefix for AWS resource names"
  type        = string
  default     = "ecommerce"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Optional list of two AZs in the target region (leave empty to auto-select the first two available AZs)"
  type        = list(string)
  default     = []
}

variable "public_subnet_cidrs" {
  description = "Two public subnet CIDRs (one per AZ)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

# ── Container Images & Scaling ────────────────────────────────────────────────

variable "image_tag" {
  description = "Docker image tag pushed to ECR for both backend and frontend"
  type        = string
  default     = "v1"
}

variable "backend_desired_count" {
  description = "Fixed number of backend Fargate tasks (4 for 100-200 concurrent users; set 0 when idle)"
  type        = number
  default     = 4
}

variable "frontend_desired_count" {
  description = "Fixed number of frontend Fargate tasks (2 across 2 AZs; set 0 when idle)"
  type        = number
  default     = 2
}

# ── Custom Domain & HTTPS (Route 53 + ACM) ────────────────────────────────────

variable "domain_name" {
  description = "Custom domain for the storefront (e.g. myshop.xyz or shop.myshop.xyz). Leave empty for HTTP-only via ALB DNS."
  type        = string
  default     = ""
}

variable "root_domain_name" {
  description = "Root Route 53 hosted zone domain if domain_name is a subdomain (e.g. myshop.xyz). Leave empty when domain_name is already the root domain."
  type        = string
  default     = ""
}

variable "create_route53_zone" {
  description = "Create a new Route 53 Hosted Zone (true if domain was bought outside AWS; false if Route 53 already has the zone)"
  type        = bool
  default     = true
}

# ── Backend Non-Secret Config ─────────────────────────────────────────────────

variable "supabase_db_host" {
  description = "Supabase pooler host (e.g. aws-0-eu-west-1.pooler.supabase.com)"
  type        = string
}

variable "supabase_db_port" {
  description = "Supabase Transaction pooler port (6543 recommended for high concurrency)"
  type        = number
  default     = 6543
}

variable "supabase_db_name" {
  type    = string
  default = "postgres"
}

variable "supabase_db_user" {
  description = "Supabase DB user (e.g. postgres.<project-ref>)"
  type        = string
}

variable "supabase_db_ssl_mode" {
  type    = string
  default = "require"
}

variable "supabase_url" {
  description = "Supabase project URL (https://<project-ref>.supabase.co)"
  type        = string
}

variable "supabase_storage_bucket" {
  description = "Supabase Storage bucket name"
  type        = string
}

variable "supabase_storage_bucket_public" {
  type    = bool
  default = false
}

variable "pinecone_index_name" {
  type = string
}

variable "pinecone_namespace" {
  type = string
}

variable "pinecone_vector_field" {
  type    = string
  default = "image_vector"
}

variable "pinecone_dimension" {
  type    = number
  default = 512
}

variable "pinecone_metric" {
  type    = string
  default = "cosine"
}

variable "pinecone_cloud" {
  type    = string
  default = "aws"
}

variable "pinecone_region" {
  type    = string
  default = "us-east-1"
}

variable "jwt_algorithm" {
  type    = string
  default = "HS256"
}

variable "jwt_access_token_expire_minutes" {
  type    = number
  default = 30
}

variable "jwt_issuer" {
  type    = string
  default = "image-search-api"
}

variable "jwt_audience" {
  type    = string
  default = "image-search-web"
}

# ── Backend Secrets (stored in AWS Secrets Manager) ───────────────────────────

variable "supabase_db_password" {
  description = "Supabase PostgreSQL password"
  type        = string
  sensitive   = true
}

variable "supabase_secret_key" {
  description = "Supabase server-side secret key (sb_secret_... or service_role)"
  type        = string
  sensitive   = true
}

variable "pinecone_api_key" {
  description = "Pinecone API key"
  type        = string
  sensitive   = true
}

variable "jwt_secret" {
  description = "Production JWT signing secret (at least 32 random chars)"
  type        = string
  sensitive   = true
}
