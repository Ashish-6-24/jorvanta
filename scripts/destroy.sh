#!/usr/bin/env bash
# Safely tear down Kubernetes Gateways, LoadBalancers, PVCs, and namespaces in dependency
# order before running `terraform destroy` so no orphan NLB, EBS, NAT, Logs, or Secrets remain.
#
# Usage:
#   ./scripts/destroy.sh                  # delete Kubernetes workloads + main Terraform stack
#   ./scripts/destroy.sh --bootstrap      # also destroy terraform/bootstrap S3 state bucket when empty
#   ./scripts/destroy.sh --bootstrap-only # destroy only terraform/bootstrap state bucket
#   ./scripts/destroy.sh --yes            # skip interactive confirmation prompt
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
    -h|--help)        sed -n "2,9p" "$0"; exit 0 ;;
    *)                die "Unknown option: $arg (see --help)" ;;
  esac
done

REGION="$(get_region)"
ACCOUNT="unknown"
if command -v aws >/dev/null 2>&1; then
  ACCOUNT="$(aws sts get-caller-identity --query Account --output text 2>/dev/null || echo unknown)"
fi
CLUSTER="${CLUSTER:-$(terraform -chdir=terraform output -raw cluster_name 2>/dev/null || tfvar cluster_name jorvanta-eks)}"
VPC_ID=""
if [ "$DO_MAIN" -eq 1 ]; then
  VPC_ID="$(terraform -chdir=terraform output -raw vpc_id 2>/dev/null || true)"
fi

if [ "$YES" -eq 0 ] && [ -t 0 ]; then
  echo "This will DESTROY cluster '$CLUSTER' in $REGION (AWS Account: $ACCOUNT) and all PVCs/LoadBalancers."
  [ "$DO_BOOT" -eq 1 ] && echo "It will also DESTROY the Terraform remote state S3 bucket."
  read -r -p "Type the cluster name ($CLUSTER) to confirm: " answer
  [ "$answer" = "$CLUSTER" ] || die "Cancelled"
fi

# Strip finalizers on stuck cert-manager / ExternalSecret objects if a namespace stalls Terminating.
strip_stuck_finalizers() {
  local ns kind obj
  for ns in "$@"; do
    for kind in challenges.acme.cert-manager.io orders.acme.cert-manager.io \
                certificaterequests.cert-manager.io certificates.cert-manager.io \
                externalsecrets.external-secrets.io; do
      while IFS= read -r obj; do
        [ -n "$obj" ] || continue
        kubectl -n "$ns" patch "$obj" --type merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
      done < <(kubectl -n "$ns" get "$kind" -o name 2>/dev/null || true)
    done
  done
}

if [ "$DO_MAIN" -eq 1 ]; then
  if command -v aws >/dev/null 2>&1 && aws eks describe-cluster --name "$CLUSTER" --region "$REGION" >/dev/null 2>&1; then
    aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION" >/dev/null || true
  fi

  if command -v kubectl >/dev/null 2>&1 && kubectl cluster-info >/dev/null 2>&1; then
    say "1/6 Stopping Argo CD reconciliation (stripping Application finalizers first)"
    # Strip finalizers before deleting so Argo CD does not cascade-kill Envoy/ESO/cert-manager
    # while app Gateways, LoadBalancers, and ExternalSecrets still need those controllers alive.
    for _ in 1 2; do
      while IFS= read -r app; do
        [ -n "$app" ] || continue
        kubectl -n argocd patch "$app" --type merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
        kubectl -n argocd delete "$app" --ignore-not-found=true --wait=false >/dev/null 2>&1 || true
      done < <(kubectl -n argocd get applications.argoproj.io -o name 2>/dev/null || true)
      kubectl delete -f gitops/argocd/platform.yml --ignore-not-found=true --wait=false >/dev/null 2>&1 || true
      sleep 5
    done
    ok "Argo CD applications detached"

    if command -v helm >/dev/null 2>&1; then
      helm uninstall jorvanta -n jorvanta --wait >/dev/null 2>&1 || true
    fi

    say "2/6 Deleting Gateways, LoadBalancers, PVCs, and app namespaces (while controllers stay alive)"
    kubectl delete gateway --all -A --ignore-not-found=true || true
    # spec.type is not a supported field-selector on all K8s versions; filter via jsonpath instead.
    while IFS=' ' read -r lb_ns lb_name; do
      [ -n "${lb_name:-}" ] || continue
      kubectl -n "$lb_ns" delete svc "$lb_name" --ignore-not-found=true || true
    done < <(kubectl get svc -A -o jsonpath='{range .items[?(@.spec.type=="LoadBalancer")]}{.metadata.namespace}{" "}{.metadata.name}{"\n"}{end}' 2>/dev/null || true)
    kubectl delete pvc --all -A --ignore-not-found=true || true

    for ns in jorvanta monitoring; do
      if ! kubectl delete namespace "$ns" --ignore-not-found=true --timeout=3m; then
        warn "Namespace $ns slow to terminate; stripping stuck cert-manager/ESO finalizers"
        strip_stuck_finalizers "$ns"
        kubectl delete namespace "$ns" --ignore-not-found=true --timeout=2m || warn "Namespace $ns still terminating"
      fi
    done

    say "3/6 Polling until 0 LoadBalancer Services and 0 PVCs remain (max 10m)"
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

    say "4/6 Removing controller namespaces (Envoy Gateway, ESO, cert-manager, Kyverno, Argo Rollouts)"
    for ns in envoy-gateway-system cert-manager external-secrets kyverno argo-rollouts; do
      kubectl delete namespace "$ns" --ignore-not-found=true --wait=false >/dev/null 2>&1 || true
    done
    ok "Controller namespaces scheduled for removal"
  else
    warn "kubectl cannot reach $CLUSTER in $REGION; skipping in-cluster drain"
  fi

  say "5/6 Removing in-cluster Terraform state and waiting for AWS VPC ELB/SG cleanup (max 3m)"
  if [ -f "terraform/backend.hcl" ]; then
    terraform -chdir=terraform state rm 'helm_release.argocd[0]' >/dev/null 2>&1 || true
    terraform -chdir=terraform state rm 'kubernetes_storage_class_v1.gp3' >/dev/null 2>&1 || true
  fi

  if [ -n "$VPC_ID" ] && command -v aws >/dev/null 2>&1; then
    SG="" CLB="" NLB=""
    for _ in $(seq 1 12); do
      SG="$(aws ec2 describe-security-groups --region "$REGION" \
        --filters "Name=vpc-id,Values=$VPC_ID" "Name=group-name,Values=k8s-elb-*" \
        --query "SecurityGroups[].GroupId" --output text 2>/dev/null || true)"
      CLB="$(aws elb describe-load-balancers --region "$REGION" \
        --query "LoadBalancerDescriptions[?VPCId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || true)"
      NLB="$(aws elbv2 describe-load-balancers --region "$REGION" \
        --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || true)"
      [ -z "$SG$CLB$NLB" ] && break
      echo "  waiting for AWS to finish removing ELB/NLB/SGs in $VPC_ID..."
      sleep 15
    done
    [ -z "$SG$CLB$NLB" ] || die "Orphaned resources in $VPC_ID: SG=[$SG] CLB=[$CLB] NLB=[$NLB]"
    ok "No orphaned ELBs or k8s-elb-* security groups in $VPC_ID"
  fi

  say "6/6 Running terraform destroy ($REGION)"
  terraform -chdir=terraform destroy -auto-approve

  if command -v aws >/dev/null 2>&1; then
    # Remove any EKS control-plane CloudWatch log group auto-recreated during cluster shutdown.
    aws logs delete-log-group --log-group-name "/aws/eks/${CLUSTER}/cluster" --region "$REGION" >/dev/null 2>&1 || true

    say "Post-destroy zero-orphan check ($REGION, Account $ACCOUNT)"
    ORPHAN_VOLS="$(aws ec2 describe-volumes --region "$REGION" --filters Name=status,Values=available \
      --query "Volumes[].VolumeId" --output text 2>/dev/null || true)"
    ORPHAN_NATS="$(aws ec2 describe-nat-gateways --region "$REGION" --filter Name=state,Values=pending,available \
      --query "NatGateways[].NatGatewayId" --output text 2>/dev/null || true)"
    ORPHAN_EIPS="$(aws ec2 describe-addresses --region "$REGION" \
      --query "Addresses[?AssociationId==null].AllocationId" --output text 2>/dev/null || true)"
    ORPHAN_SECRETS="$(aws secretsmanager list-secrets --region "$REGION" \
      --query "SecretList[?starts_with(Name, 'jorvanta/')].Name" --output text 2>/dev/null || true)"
    ORPHAN_LOGS="$(aws logs describe-log-groups --region "$REGION" \
      --log-group-name-prefix "/aws/eks/${CLUSTER}" \
      --query "logGroups[].logGroupName" --output text 2>/dev/null || true)"
    if [ -z "$ORPHAN_VOLS" ]; then ok "0 unattached EBS volumes"; else warn "Unattached EBS volumes: $ORPHAN_VOLS"; fi
    if [ -z "$ORPHAN_NATS" ]; then ok "0 active NAT Gateways"; else warn "Active NAT Gateways: $ORPHAN_NATS"; fi
    if [ -z "$ORPHAN_EIPS" ]; then ok "0 unassociated Elastic IPs"; else warn "Unassociated Elastic IPs: $ORPHAN_EIPS"; fi
    if [ -z "$ORPHAN_SECRETS" ]; then ok "0 jorvanta/* Secrets Manager"; else warn "Remaining Secrets Manager secrets: $ORPHAN_SECRETS"; fi
    if [ -z "$ORPHAN_LOGS" ]; then ok "0 EKS CloudWatch log groups"; else warn "Remaining EKS log groups: $ORPHAN_LOGS"; fi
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
