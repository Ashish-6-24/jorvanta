variable "admin_cidr" {
  description = "CIDR block allowed to reach the public EKS Kubernetes API endpoint (replace with <YOUR_PUBLIC_IP>/32)"
  type        = string
  default     = "192.0.2.1/32"

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a valid IPv4 CIDR block (for example 203.0.113.10/32)."
  }
}

variable "alert_email" {
  description = "Optional email address for the AWS Budget guardrail alert (empty disables the budget resource)"
  type        = string
  default     = ""
}

variable "argocd_chart_version" {
  description = "argo-cd Helm chart version (pinned)"
  type        = string
  default     = "10.18.2"
}

variable "aws_region" {
  description = "AWS region for the EKS cluster and every AWS resource"
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier (for example us-east-1)."
  }
}

variable "backup_bucket_name" {
  description = "Override the MySQL backup S3 bucket name. null = jorvanta-mysql-backups-<account-id>-<region>"
  type        = string
  default     = null
}

variable "cluster_name" {
  description = "EKS cluster name (also the VPC name and prefix for IAM roles)"
  type        = string
  default     = "jorvanta-eks"
}

variable "cluster_version" {
  description = "Kubernetes version for EKS (verify supported versions with: aws eks describe-cluster-versions)"
  type        = string
  default     = "1.36"
}

variable "enable_argocd" {
  description = "Install ArgoCD from Terraform. Set false to install it by hand."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = "Monthly AWS Budget alert threshold in USD when alert_email is set"
  type        = number
  default     = 2

  validation {
    condition     = var.monthly_budget_usd >= 1
    error_message = "monthly_budget_usd must be at least 1 USD."
  }
}

variable "node_capacity_type" {
  description = "EKS Managed Node Group capacity type (SPOT for <$1 ephemeral proof runs, ON_DEMAND for stability)"
  type        = string
  default     = "SPOT"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_desired_count" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 2
}

variable "node_disk_size" {
  description = "Root volume per worker node in GiB (Ollama model + images + system pods need >= 30 GiB)"
  type        = number
  default     = 30

  validation {
    condition     = var.node_disk_size >= 20
    error_message = "node_disk_size must be at least 20 GiB."
  }
}

variable "node_instance_types" {
  description = "Worker node instance types (app + MySQL + Ollama + observability fit cleanly on 2x t3a.large)"
  type        = list(string)
  default     = ["t3a.large", "t3.large"]
}

variable "node_max_count" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}

variable "node_min_count" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "single_nat_gateway" {
  description = "Use one shared NAT Gateway across private subnets (~3x cheaper for ephemeral demos; false for multi-AZ HA)"
  type        = bool
  default     = true
}
