output "aws_region" {
  description = "Region of this deployment (single source of truth: var.aws_region)"
  value       = var.aws_region
}

output "backup_bucket_name" {
  description = "S3 bucket provisioned for MySQL backup archives"
  value       = aws_s3_bucket.backups.bucket
}

output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "configure_kubectl" {
  description = "Point kubectl at the new EKS cluster"
  value       = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}"
}

output "ebs_csi_role_arn" {
  description = "IAM role bound to the EBS CSI controller via EKS Pod Identity"
  value       = module.ebs_csi_pod_identity.iam_role_arn
}

output "external_secrets_role_arn" {
  description = "IAM role External Secrets Operator assumes through EKS Pod Identity"
  value       = module.external_secrets_pod_identity.iam_role_arn
}

output "mysql_backup_role_arn" {
  description = "IAM role bound to MySQL backup jobs via EKS Pod Identity"
  value       = module.mysql_backup_pod_identity.iam_role_arn
}

output "next_steps" {
  description = "Ordered commands after terraform apply to deploy Jorvanta and tear down within budget"
  value       = <<-EOT
    1. aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}
    2. Overwrite /jorvanta/* SSM SecureString parameters via AWS CLI
    3. ./scripts/deploy.sh                # or helm upgrade --install jorvanta ./helm/jorvanta -n jorvanta --create-namespace -f ./helm/jorvanta/values.yaml -f ./helm/jorvanta/values-eks.yaml
    4. ./scripts/destroy.sh               # deletes namespaces/NLB/PVCs before terraform destroy
  EOT
}

output "vpc_id" {
  description = "VPC ID (used by teardown orphan checks)"
  value       = module.vpc.vpc_id
}
