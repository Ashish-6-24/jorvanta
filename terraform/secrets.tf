# Secrets Manager containers only. Values are written out-of-band by ./scripts/set-secrets.sh
# so no real secret enters Terraform state or Git. $0.40/secret/month prorated.
resource "aws_secretsmanager_secret" "mysql" {
  name                    = "jorvanta/mysql"
  description             = "Jorvanta MySQL credentials (JSON: root_password, app_password, tls_truststore_password)"
  recovery_window_in_days = 0
  tags                    = local.tags
}
resource "aws_secretsmanager_secret" "monitoring" {
  name                    = "jorvanta/monitoring"
  description             = "Jorvanta Grafana admin password (JSON: grafana_password)"
  recovery_window_in_days = 0
  tags                    = local.tags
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
