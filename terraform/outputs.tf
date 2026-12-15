output "aws_region" {
  description = "Region of this deployment (single source of truth: var.aws_region)"
  value       = var.aws_region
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

output "next_steps" {
  description = "Ordered commands after terraform apply to deploy Jorvanta and tear down within budget"
  value       = <<-EOT
    1. aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}
    2. ./scripts/set-secrets.sh --generate
    3. ./scripts/configure.sh --region ${var.aws_region}
    4. ./scripts/deploy.sh                # applies namespaces, GitOps platform + Jorvanta, waits for rollout
    5. ./scripts/destroy.sh               # drains NLBs/PVCs before terraform destroy
  EOT
}

output "vpc_id" {
  description = "VPC ID (used by teardown orphan checks)"
  value       = module.vpc.vpc_id
}
