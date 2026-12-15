#!/usr/bin/env bash
# Safely tear down Kubernetes LoadBalancers, Gateways, and PVCs before running `terraform destroy`.
# Usage:
#   ./scripts/destroy.sh                  # delete Kubernetes workloads + main Terraform stack
#   ./scripts/destroy.sh --bootstrap      # also destroy terraform/bootstrap S3 state bucket when empty
#   ./scripts/destroy.sh --bootstrap-only # destroy only terraform/bootstrap state bucket
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck source=scripts/lib.sh
. scripts/lib.sh

DO_MAIN=1 DO_BOOT=0 YES=0
for arg in "$@"; do
  case "$arg" in
    --bootstrap)      DO_BOOT=1 ;;
    --bootstrap-only) DO_MAIN=0; DO_BOOT=1 ;;
    --yes)            YES=1 ;;
    -h|--help)        sed -n "2,7p" "$0"; exit 0 ;;
    *)                die "Unknown option: $arg (see --help)" ;;
  esac
done

REGION="$(get_region)"
CLUSTER="${CLUSTER:-$(terraform -chdir=terraform output -raw cluster_name 2>/dev/null || tfvar cluster_name jorvanta-eks)}"
VPC_ID=""
if [ "$DO_MAIN" -eq 1 ]; then
  VPC_ID="$(terraform -chdir=terraform output -raw vpc_id 2>/dev/null || true)"
fi

if [ "$YES" -eq 0 ] && [ -t 0 ]; then
  echo "This will DESTROY cluster '$CLUSTER' in $REGION (and all PVCs/LoadBalancers)."
  [ "$DO_BOOT" -eq 1 ] && echo "It will also DESTROY the Terraform remote state S3 bucket."
  read -r -p "Type the cluster name ($CLUSTER) to confirm: " answer
  [ "$answer" = "$CLUSTER" ] || die "Cancelled"
fi

if [ "$DO_MAIN" -eq 1 ]; then
  if command -v aws >/dev/null 2>&1 && aws eks describe-cluster --name "$CLUSTER" --region "$REGION" >/dev/null 2>&1; then
    aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION" >/dev/null || true
  fi

  if command -v kubectl >/dev/null 2>&1 && kubectl cluster-info >/dev/null 2>&1; then
    say "1/5 Deleting Argo CD applications and releasing managed workloads"
    kubectl delete -f gitops/argocd/platform.yml --ignore-not-found=true >/dev/null 2>&1 || true
    kubectl delete applications.argoproj.io --all -n argocd --wait=false >/dev/null 2>&1 || true
    sleep 10

    if command -v helm >/dev/null 2>&1; then
      helm uninstall jorvanta -n jorvanta --wait >/dev/null 2>&1 || true
    fi

    say "2/5 Deleting Gateways, LoadBalancer Services, and PVCs"
    kubectl delete gateway --all -A --ignore-not-found=true || true
    kubectl delete svc --all-namespaces --field-selector spec.type=LoadBalancer --ignore-not-found=true || true
    kubectl delete pvc --all -A --ignore-not-found=true || true
    for ns in jorvanta monitoring cert-manager external-secrets; do
      kubectl delete namespace "$ns" --ignore-not-found=true --timeout=5m || warn "Namespace $ns slow to terminate"
    done

    say "3/5 Polling until 0 LoadBalancer Services and 0 PVCs remain (max 10m)"
    LB=1 PVC=1
    for _ in $(seq 1 30); do
      LB="$(kubectl get svc -A --no-headers 2>/dev/null | grep -c LoadBalancer || true)"
      PVC="$(kubectl get pvc -A --no-headers 2>/dev/null | wc -l | tr -d " ")"
      [ "$LB" = "0" ] && [ "$PVC" = "0" ] && break
      echo "  waiting... load balancers: $LB, PVCs: $PVC"
      sleep 20
    done
    if [ "$LB" != "0" ] || [ "$PVC" != "0" ]; then
      die "LoadBalancers ($LB) or PVCs ($PVC) still remain; clean up before destroying VPC"
    fi
    ok "No LoadBalancer services or PVCs remain"
  else
    warn "kubectl cannot reach $CLUSTER in $REGION; skipping in-cluster drain"
  fi

  say "4/5 Removing in-cluster Terraform resources and verifying AWS VPC has no orphan ELB/SGs"
  if [ -f "terraform/backend.hcl" ]; then
    terraform -chdir=terraform state rm 'helm_release.argocd[0]' >/dev/null 2>&1 || true
    terraform -chdir=terraform state rm 'kubernetes_storage_class_v1.gp3' >/dev/null 2>&1 || true
  fi

  if [ -n "$VPC_ID" ] && command -v aws >/dev/null 2>&1; then
    SG="$(aws ec2 describe-security-groups --region "$REGION" \
      --filters "Name=vpc-id,Values=$VPC_ID" "Name=group-name,Values=k8s-elb-*" \
      --query "SecurityGroups[].GroupId" --output text 2>/dev/null || true)"
    CLB="$(aws elb describe-load-balancers --region "$REGION" \
      --query "LoadBalancerDescriptions[?VPCId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || true)"
    NLB="$(aws elbv2 describe-load-balancers --region "$REGION" \
      --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || true)"
    [ -z "$SG$CLB$NLB" ] || die "Orphaned resources in $VPC_ID: SG=[$SG] CLB=[$CLB] NLB=[$NLB]"
    ok "No orphaned ELBs or k8s-elb-* security groups in $VPC_ID"
  fi

  say "5/5 Running terraform destroy ($REGION)"
  terraform -chdir=terraform destroy -auto-approve

  if command -v aws >/dev/null 2>&1; then
    say "Checking for leftover unattached EBS volumes in $REGION"
    aws ec2 describe-volumes --region "$REGION" --filters Name=status,Values=available \
      --query "Volumes[].{ID:VolumeId,Size:Size}" --output table || true
  fi
fi

if [ "$DO_BOOT" -eq 1 ]; then
  say "Destroying bootstrap remote state bucket"
  if [ -f terraform/backend.hcl ]; then
    LEFT="$(terraform -chdir=terraform state list 2>/dev/null | wc -l | tr -d " " || echo 0)"
    [ "$LEFT" = "0" ] || die "Main state still tracks $LEFT resources; destroy main stack first"
  fi
  terraform -chdir=terraform/bootstrap init -input=false >/dev/null
  terraform -chdir=terraform/bootstrap destroy -auto-approve -var="region=$REGION"
  rm -f terraform/backend.hcl
  ok "Bootstrap state bucket removed"
fi

echo "Teardown complete. Confirm zero ongoing charges in AWS Billing."
