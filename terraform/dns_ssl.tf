locals {
  enable_https = var.domain_name != ""
  zone_domain  = var.root_domain_name != "" ? var.root_domain_name : var.domain_name
  zone_id = local.enable_https ? (
    var.create_route53_zone
    ? aws_route53_zone.main[0].zone_id
    : data.aws_route53_zone.existing[0].zone_id
  ) : null
}

# ── Route 53 Hosted Zone ──────────────────────────────────────────────────────

resource "aws_route53_zone" "main" {
  count = local.enable_https && var.create_route53_zone ? 1 : 0

  name          = local.zone_domain
  force_destroy = true
}

data "aws_route53_zone" "existing" {
  count = local.enable_https && !var.create_route53_zone ? 1 : 0

  name         = local.zone_domain
  private_zone = false
}

# ── ACM Certificate (HTTPS, free) ─────────────────────────────────────────────

resource "aws_acm_certificate" "main" {
  count = local.enable_https ? 1 : 0

  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "acm_validation" {
  count = local.enable_https ? 1 : 0

  allow_overwrite = true
  zone_id         = local.zone_id
  name            = tolist(aws_acm_certificate.main[0].domain_validation_options)[0].resource_record_name
  type            = tolist(aws_acm_certificate.main[0].domain_validation_options)[0].resource_record_type
  records         = [tolist(aws_acm_certificate.main[0].domain_validation_options)[0].resource_record_value]
  ttl             = 60
}

resource "aws_acm_certificate_validation" "main" {
  count = local.enable_https ? 1 : 0

  certificate_arn         = aws_acm_certificate.main[0].arn
  validation_record_fqdns = [aws_route53_record.acm_validation[0].fqdn]
}

# ── Route 53 Alias A Record -> ALB ────────────────────────────────────────────

resource "aws_route53_record" "app_a" {
  count = local.enable_https ? 1 : 0

  zone_id = local.zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_lb.main.dns_name
    zone_id                = aws_lb.main.zone_id
    evaluate_target_health = true
  }
}
