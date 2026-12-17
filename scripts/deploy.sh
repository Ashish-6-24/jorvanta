#!/usr/bin/env bash
# Validate preflight configuration and deploy GitOps platform + Jorvanta after `terraform apply`
# (or pass --infra to run terraform init/apply first).
#
# Usage:
#   ./scripts/deploy.sh           # preflight checks + apply namespaces & ArgoCD app-of-apps
#   ./scripts/deploy.sh --infra   # also runs terraform init && terraform apply first
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck source=scripts/lib.sh
. scripts/lib.sh

DO_INFRA=0
for arg in "$@"; do
  case "$arg" in
    --infra)   DO_INFRA=1 ;;
    -h|--help) sed -n "2,7p" "$0"; exit 0 ;;
    *)         die "Unknown option: $arg (see --help)" ;;
  esac
done

for bin in kubectl helm aws git terraform jq curl; do
  command -v "$bin" >/dev/null || die "Missing required CLI: $bin"
done

if [ "$DO_INFRA" -eq 1 ]; then
  [ -f terraform/backend.hcl ] || die "Missing terraform/backend.hcl (bootstrap remote state first)"
  say "Applying Terraform infrastructure"
  terraform -chdir=terraform init -backend-config=backend.hcl
  terraform -chdir=terraform apply
fi

REGION="$(get_region)"
CLUSTER="${CLUSTER:-$(terraform -chdir=terraform output -raw cluster_name 2>/dev/null || tfvar cluster_name jorvanta-eks)}"

say "Preflight checks ($CLUSTER in $REGION)"
CURRENT_IP="$(curl -fsS https://checkip.amazonaws.com | tr -d "[:space:]")"
ADMIN_CIDR="$(tfvar admin_cidr)"
[ -n "$ADMIN_CIDR" ] || die "admin_cidr not set: add it to terraform/terraform.tfvars (copy terraform.tfvars.example) or export TF_VAR_admin_cidr"
if [[ "$ADMIN_CIDR" == */32 && "$CURRENT_IP/32" != "$ADMIN_CIDR" ]]; then
  die "admin_cidr=$ADMIN_CIDR does not match current public IP $CURRENT_IP/32; update terraform/terraform.tfvars or TF_VAR_admin_cidr and apply before deploying."
fi
ok "EKS API CIDR matches current public IP ($ADMIN_CIDR)"
aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION" >/dev/null
ok "kubeconfig updated -> $(kubectl config current-context)"

kubectl get nodes >/dev/null || die "Cannot reach Kubernetes nodes"
ok "$(kubectl get nodes --no-headers | wc -l | tr -d " ") worker nodes ready"

kubectl -n argocd get deploy argocd-server >/dev/null 2>&1 \
  || die "Argo CD not found in namespace argocd (ensure terraform apply completed with enable_argocd=true)"
ok "Argo CD server reachable"

if grep -q "__GH_OWNER__\|__AWS_REGION__\|__DOCKERHUB_USER__\|__DOMAIN__\|__EMAIL__" gitops/argocd/platform.yml gitops/argocd/platform/*.yml gitops/external-secrets/secret-store.yml gitops/cert-manager/cluster-issuer.yml helm/jorvanta/values.yaml; then
  die "Unconfigured placeholders found (__GH_OWNER__, __AWS_REGION__, __DOCKERHUB_USER__, __DOMAIN__, or __EMAIL__). Run ./scripts/configure.sh and patch remaining values."
fi
ok "No critical placeholders left in GitOps manifests"

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
git ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1 \
  || die "Branch \"$BRANCH\" is not pushed to origin; Argo CD pulls from GitHub."
[ -z "$(git log "origin/$BRANCH..$BRANCH" --oneline 2>/dev/null || true)" ] \
  || warn "Local commits exist that are not pushed yet; Argo CD syncs origin/$BRANCH"
ok "Remote branch origin/$BRANCH verified"

for secret in jorvanta/mysql jorvanta/monitoring; do
  val="$(aws secretsmanager get-secret-value --secret-id "$secret" --region "$REGION" \
    --query "SecretString" --output text 2>/dev/null || true)"
  [ -n "$val" ] && [ "$val" != "{}" ] \
    || die "Secrets Manager secret $secret is missing or empty. Run: ./scripts/set-secrets.sh --generate"
  case "$secret" in
    jorvanta/mysql)
      jq -e '(.root_password // "") != "" and (.app_password // "") != "" and (.tls_truststore_password // "") != ""' >/dev/null <<<"$val" \
        || die "$secret is missing root_password, app_password, or tls_truststore_password. Run: ./scripts/set-secrets.sh --force"
      ;;
    jorvanta/monitoring)
      jq -e '(.grafana_password // "") != ""' >/dev/null <<<"$val" \
        || die "$secret is missing grafana_password. Run: ./scripts/set-secrets.sh --force"
      ;;
  esac
done
ok "Secrets Manager secrets populated"

say "Applying baseline namespaces and Argo CD platform app-of-apps"
kubectl apply -f gitops/namespaces/namespaces.yml >/dev/null
kubectl apply -f gitops/argocd/platform.yml >/dev/null
ok "Argo CD app-of-apps applied (reconciling Waves -3 through 1)"

say "Waiting for External Secrets ClusterSecretStore"
if wait_for external-secrets deploy/external-secrets 600; then
  for _ in $(seq 1 36); do
    ready="$(kubectl get clustersecretstore aws-secrets-manager \
      -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)"
    [ "$ready" = "True" ] && break
    sleep 10
  done
  if [ "${ready:-}" = "True" ]; then
    ok "ClusterSecretStore aws-secrets-manager Ready"
  else
    warn "ClusterSecretStore not Ready yet: check kubectl -n external-secrets logs deploy/external-secrets"
  fi
fi

say "Waiting for Jorvanta rollout (Ollama model pull on first boot may take 3-5 minutes)"
if wait_for jorvanta rollout/backend 900; then
  kubectl -n jorvanta get rollout backend >/dev/null 2>&1 && ok "Backend Rollout created"
fi

ADDR=""
for _ in $(seq 1 30); do
  ADDR="$(kubectl -n jorvanta get gateway jorvanta-gateway \
    -o jsonpath='{.status.addresses[0].value}' 2>/dev/null || true)"
  [ -n "$ADDR" ] && break
  sleep 10
done

echo
echo "=== Deployment Summary ==="
kubectl -n argocd get applications \
  -o custom-columns=NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status 2>/dev/null || true
if [ -n "$ADDR" ]; then
  ok "Gateway NLB address: $ADDR"
else
  warn "Gateway address pending: kubectl -n jorvanta get gateway jorvanta-gateway"
fi
echo "Grafana port-forward: kubectl -n monitoring port-forward svc/observability-grafana 3000:80"
echo "Argo CD port-forward: kubectl -n argocd port-forward svc/argocd-server 8080:80"
