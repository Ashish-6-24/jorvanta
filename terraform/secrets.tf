# Only the SSM SecureString containers are created here ($0/mo Standard tier).
# Overwrite placeholder values out-of-band via ./scripts/set-secrets.sh so no real secret enters state or Git.
locals {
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
