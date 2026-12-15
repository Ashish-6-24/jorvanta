#!/usr/bin/env bash
# Configure repo owner/branch, AWS region, domain, and Let's Encrypt email across GitOps, Helm, and Terraform.
# Usage:
#   ./scripts/configure.sh --repo OWNER/jorvanta --region ap-southeast-2 --domain jorvanta.example.com --email you@example.com
#   ./scripts/configure.sh   # interactive prompt fallback
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck source=scripts/lib.sh
. scripts/lib.sh

REPO="" BRANCH="" REGION="" DOMAIN="" EMAIL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo)    REPO="${2:-}";   shift 2 ;;
    --branch)  BRANCH="${2:-}"; shift 2 ;;
    --region)  REGION="${2:-}"; shift 2 ;;
    --domain)  DOMAIN="${2:-}"; shift 2 ;;
    --email)   EMAIL="${2:-}";  shift 2 ;;
    -h|--help) sed -n "2,6p" "$0"; exit 0 ;;
    *)         die "Unknown option: $1 (see --help)" ;;
  esac
done

sedi() {
  [ -f "$2" ] || die "File not found: $2"
  sed -i.bak -E "$1" "$2" && rm -f "$2.bak"
}

if [ -z "$REPO$BRANCH$REGION$DOMAIN$EMAIL" ]; then
  [ -t 0 ] || die "No flags provided and stdin is non-interactive; pass --repo/--region/--domain/--email"
  read -r -p "Domain (e.g. jorvanta.example.com, or blank for HTTP-only NLB): " DOMAIN
  read -r -p "Email for Let's Encrypt alerts: " EMAIL
  read -r -p "GitHub repo (OWNER/REPO, e.g. Ashish-6-24/jorvanta): " REPO
  if [ -z "$REGION" ]; then
    DEFAULT_REGION="$(terraform -chdir=terraform output -raw aws_region 2>/dev/null || tfvar aws_region us-east-1)"
    read -r -p "AWS region [${DEFAULT_REGION}]: " REGION
    REGION="${REGION:-$DEFAULT_REGION}"
  fi
fi

if [ -n "$REPO" ]; then
  [[ "$REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || die "--repo must be OWNER/REPO"
  OWNER="${REPO%%/*}"
  OWNER_LOWER="$(echo "$OWNER" | tr "[:upper:]" "[:lower:]")"
  REPO_LOWER="$(echo "${REPO#*/}" | tr "[:upper:]" "[:lower:]")"
  say "Updating GitOps, CODEOWNERS, Cosign policy, and Helm/Bake refs for $OWNER/$REPO_LOWER"
  for f in gitops/argocd/*.yml gitops/argocd/platform/*.yml; do
    [ -f "$f" ] || continue
    sedi "s|https://github\.com/(__GH_OWNER__|[A-Za-z0-9._-]+)/jorvanta\.git|https://github.com/${REPO}.git|g" "$f"
    sedi "s|ghcr\.io/(__GH_OWNER__|[a-z0-9._-]+)/charts|ghcr.io/${OWNER_LOWER}/charts|g" "$f"
  done
  sedi "s|@__GH_OWNER__|@${OWNER}|g; s|@Ashish-6-24|@${OWNER}|g" .github/CODEOWNERS
  sedi "s|ghcr\.io/[^/]+/jorvanta-backend|ghcr.io/${OWNER_LOWER}/jorvanta-backend|g" helm/jorvanta/values.yaml
  sedi "s|ghcr\.io/[^/]+/jorvanta-backend|ghcr.io/${OWNER_LOWER}/jorvanta-backend|g" k8s/app/backend_rollout.yml
  sedi "s|ghcr\.io/[^/]+/jorvanta-backend|ghcr.io/${OWNER_LOWER}/jorvanta-backend|g" backend/docker-bake.hcl
  sedi "s|github\.com/[^/]+/jorvanta|github.com/${OWNER}/${REPO_LOWER}|g" backend/docker-bake.hcl
  sedi "s|ghcr\.io/[^/]+/jorvanta-backend|ghcr.io/${OWNER_LOWER}/jorvanta-backend|g; s|github\\\.com/[^/]+/jorvanta|github\\\\.com/${OWNER_LOWER}/${REPO_LOWER}|g" k8s/policies/verify-backend-image-signature.yml
  sedi "s|^(repo_url:[[:space:]]*).*|\1https://github.com/${REPO}.git|" ansible/group_vars/jorvanta.yml
  ok "Repository references updated"
fi

if [ -n "$BRANCH" ]; then
  say "Setting GitOps targetRevision -> $BRANCH"
  for f in gitops/argocd/*.yml gitops/argocd/platform/*.yml; do
    [ -f "$f" ] || continue
    sedi "s|^([[:space:]]*targetRevision:[[:space:]]*)(main|master|[A-Za-z0-9._/-]+)([[:space:]]*)$|\1${BRANCH}\3|" "$f"
  done
  sedi "s|^(repo_branch:[[:space:]]*).*|\1${BRANCH}|" ansible/group_vars/jorvanta.yml
  ok "Branches updated"
fi

if [ -n "$REGION" ]; then
  [[ "$REGION" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]+$ ]] || die "Invalid AWS region: $REGION"
  say "Setting AWS region -> $REGION"
  sedi "s|__AWS_REGION__|${REGION}|g; s|(region:[[:space:]]*)[a-z0-9-]+|\1${REGION}|" gitops/external-secrets/secret-store.yml
  if grep -qE "^[[:space:]]*aws_region[[:space:]]*=" terraform/terraform.tfvars; then
    sedi "s|^[[:space:]]*aws_region[[:space:]]*=.*|aws_region = \"${REGION}\"|" terraform/terraform.tfvars
  fi
  sedi "s|^(aws_region:[[:space:]]*).*|\1${REGION}|" ansible/group_vars/jorvanta.yml
  ok "Region updated in ClusterSecretStore, terraform.tfvars, and ansible/group_vars"
fi

if [ -n "$DOMAIN" ]; then
  say "Setting Gateway domain -> $DOMAIN"
  sedi "s|__DOMAIN__|${DOMAIN}|g; s|(hostname:[[:space:]]*)[^[:space:]]+|\1${DOMAIN}|" helm/jorvanta/values.yaml
  sedi "s|__DOMAIN__|${DOMAIN}|g" k8s/gateway-https/gateway.yml
  ok "Domain updated in helm/jorvanta/values.yaml and k8s/gateway-https/gateway.yml"
fi

if [ -n "$EMAIL" ]; then
  say "Setting Let's Encrypt email -> $EMAIL"
  sedi "s|__EMAIL__|${EMAIL}|g; s|(email:[[:space:]]*)[^[:space:]]+|\1${EMAIL}|" gitops/cert-manager/cluster-issuer.yml
  ok "Email updated in gitops/cert-manager/cluster-issuer.yml"
fi

echo
echo "Review changes with: git diff"
