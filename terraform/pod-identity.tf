# EKS Pod Identity (no ServiceAccount annotations, no OIDC trust policy to maintain).

# EBS CSI driver: creates the EBS volumes behind every PVC
module "ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name                      = "${local.name}-ebs-csi"
  attach_aws_ebs_csi_policy = true

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "ebs-csi-controller-sa"
    }
  }

  tags = local.tags
}

# External Secrets Operator: reads ONLY SSM parameters under /jorvanta/* ($0/mo Standard tier)
module "external_secrets_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name                           = "${local.name}-external-secrets"
  attach_external_secrets_policy = true

  external_secrets_create_permission    = false
  external_secrets_secrets_manager_arns = []
  external_secrets_ssm_parameter_arns = [
    "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/jorvanta/*",
  ]

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "external-secrets"
      service_account = "external-secrets"
    }
  }

  tags = local.tags
}

# MySQL S3 Backup: scoped strictly to the mysql/ prefix in the backup bucket
data "aws_iam_policy_document" "mysql_backup" {
  statement {
    sid       = "ListMySQLBackupPrefix"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.backups.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["mysql/", "mysql/*"]
    }
  }

  statement {
    sid       = "WriteMySQLBackupObjects"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.backups.arn}/mysql/*"]
  }
}

resource "aws_iam_policy" "mysql_backup" {
  name        = "${local.name}-mysql-backup-s3"
  description = "Allow Jorvanta MySQL backup jobs to write archives under mysql/ in the backup S3 bucket"
  policy      = data.aws_iam_policy_document.mysql_backup.json

  tags = local.tags
}

module "mysql_backup_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name                   = "${local.name}-mysql-backup"
  additional_policy_arns = { s3_backup = aws_iam_policy.mysql_backup.arn }

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "jorvanta-backup"
      service_account = "mysql-backup"
    }
  }

  tags = local.tags
}
