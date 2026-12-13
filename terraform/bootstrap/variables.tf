variable "bucket_name" {
  description = "Override the bucket name. null = jorvanta-tfstate-<account-id>-<region> (unique per account)"
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete the bucket while it still holds state. Fine for ephemeral demos, never for production."
  type        = bool
  default     = true
}

variable "region" {
  description = "Region of the state bucket. Keep it equal to aws_region of the main config."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.region))
    error_message = "region must be a valid AWS region identifier (for example us-east-1)."
  }
}
