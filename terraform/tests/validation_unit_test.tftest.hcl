mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:root"
      user_id    = "AIDACKCEVSQ6C2EXAMPLE"
    }
  }
  mock_data "aws_iam_session_context" {
    defaults = {
      issuer_arn = "arn:aws:iam::123456789012:role/Admin"
    }
  }
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
}

mock_provider "kubernetes" {}
mock_provider "helm" {}

run "valid_default_variables_plan" {
  command = plan

  assert {
    condition     = var.cluster_version == "1.36"
    error_message = "Expected Kubernetes 1.36 default"
  }

  assert {
    condition     = var.single_nat_gateway == true
    error_message = "Expected single NAT gateway cost guardrail default"
  }
}

run "reject_invalid_aws_region" {
  command = plan

  variables {
    aws_region = "invalid-region"
  }

  expect_failures = [var.aws_region]
}

run "reject_invalid_capacity_type" {
  command = plan

  variables {
    node_capacity_type = "PREEMPTIBLE"
  }

  expect_failures = [var.node_capacity_type]
}

run "reject_too_small_node_disk" {
  command = plan

  variables {
    node_disk_size = 10
  }

  expect_failures = [var.node_disk_size]
}

run "reject_zero_monthly_budget" {
  command = plan

  variables {
    monthly_budget_usd = 0
  }

  expect_failures = [var.monthly_budget_usd]
}
