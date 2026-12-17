# AWS Budget guardrail for the ephemeral EKS lab (free tier: first budget is $0/mo).
# The resource is created only when alert_email is set; empty keeps it disabled.
resource "aws_budgets_budget" "monthly_guardrail" {
  count = var.alert_email != "" ? 1 : 0

  name         = "${var.cluster_name}-monthly-budget"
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
