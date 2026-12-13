# Only the SSM SecureString containers are created here ($0/mo Standard tier).
# Overwrite placeholder values out-of-band via AWS CLI so no real password ever enters Terraform state or Git.
locals {
  backup_bucket_name = coalesce(var.backup_bucket_name, "jorvanta-mysql-backups-${data.aws_caller_identity.current.account_id}-${var.aws_region}")

  ssm_parameters = {
    ghcr_dockerconfigjson = {
      description = "Read-only GHCR Docker config for Kyverno verification and backend pulls"
      name        = "/jorvanta/registry/ghcr-dockerconfigjson"
      value       = jsonencode({ auths = {} })
    }
    grafana_password = {
      description = "Grafana admin password (overwrite out-of-band via AWS CLI)"
      name        = "/jorvanta/monitoring/grafana-password"
      value       = "CHANGE_ME_OUT_OF_BAND"
    }
    mysql_app_password = {
      description = "MySQL application password (overwrite out-of-band via AWS CLI)"
      name        = "/jorvanta/mysql/app-password"
      value       = "CHANGE_ME_OUT_OF_BAND"
    }
    mysql_root_password = {
      description = "MySQL root password (overwrite out-of-band via AWS CLI)"
      name        = "/jorvanta/mysql/root-password"
      value       = "CHANGE_ME_OUT_OF_BAND"
    }
    slack_webhook = {
      description = "Alertmanager Slack webhook (overwrite out-of-band via AWS CLI)"
      name        = "/jorvanta/monitoring/slack-webhook"
      value       = "CHANGE_ME_OUT_OF_BAND"
    }
  }
}

resource "aws_ssm_parameter" "jorvanta" {
  for_each = local.ssm_parameters

  name        = each.value.name
  description = each.value.description
  type        = "SecureString"
  tier        = "Standard"
  value       = each.value.value

  lifecycle {
    ignore_changes = [value]
  }

  tags = local.tags
}

resource "aws_s3_bucket" "backups" {
  bucket        = local.backup_bucket_name
  force_destroy = true

  tags = local.tags
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256" # $0 AWS-managed encryption (avoids $1/mo KMS CMK fee)
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = aws_s3_bucket.backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    id     = "expire-old-dumps"
    status = "Enabled"

    filter {
      prefix = "mysql/"
    }

    expiration {
      days = 14
    }
  }
}

resource "aws_budgets_budget" "guardrail" {
  count = var.alert_email != "" ? 1 : 0

  name         = "${local.name}-monthly-cap"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }
}
