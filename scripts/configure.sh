#!/usr/bin/env bash
# Configure repo owner/branch, Docker Hub user, AWS region, domain, and Let's Encrypt email.
# Usage:
#   ./scripts/configure.sh --repo OWNER/jorvanta --dockerhub USER --region ap-southeast-2 [--domain DOMAIN --email EMAIL | --http-only]
#   ./scripts/configure.sh   # interactive prompt fallback
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck source=scripts/lib.sh
. scripts/lib.sh

REPO="" BRANCH="" DOCKERHUB="" REGION="" DOMAIN="" EMAIL="" HTTP_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repo)      REPO="${2:-}";      shift 2 ;;
    --branch)    BRANCH="${2:-}";    shift 2 ;;
    --dockerhub) DOCKERHUB="${2:-}"; shift 2 ;;
    --region)    REGION="${2:-}";    shift 2 ;;
    --domain)    DOMAIN="${2:-}";    shift 2 ;;
    --email)     EMAIL="${2:-}";     shift 2 ;;
    --http-only) HTTP_ONLY=1;        shift ;;
    -h|--help)   sed -n "2,6p" "$0"; exit 0 ;;
    *)           die "Unknown option: $1 (see --help)" ;;
  esac
done

sedi() {
  [ -f "$2" ] || die "File not found: $2"
  sed -i.bak -E "$1" "$2" && rm -f "$2.bak"
}

if [ -z "$REPO$BRANCH$DOCKERHUB$REGION$DOMAIN$EMAIL" ] && [ "$HTTP_ONLY" -eq 0 ]; then
  [ -t 0 ] || die "No flags provided and stdin is non-interactive; pass --repo/--dockerhub/--region"
  read -r -p "Domain (e.g. jorvanta.example.com, or blank for HTTP-only NLB): " DOMAIN
  [ -n "$DOMAIN" ] || HTTP_ONLY=1
  if [ -n "$DOMAIN" ]; then
    read -r -p "Email for Let's Encrypt alerts: " EMAIL
  fi
  read -r -p "GitHub repo (OWNER/REPO, e.g. Ashish-6-24/jorvanta): " REPO
  read -r -p "Docker Hub username: " DOCKERHUB
  DEFAULT_REGION="$(terraform -chdir=terraform output -raw aws_region 2>/dev/null || tfvar aws_region ap-southeast-2)"
  read -r -p "AWS region [${DEFAULT_REGION}]: " REGION
  REGION="${REGION:-$DEFAULT_REGION}"
fi

if [ -n "$REPO" ]; then
  [[ "$REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || die "--repo must be OWNER/REPO"
  OWNER="${REPO%%/*}"
  REPO_LOWER="$(echo "${REPO#*/}" | tr "[:upper:]" "[:lower:]")"
  say "Updating GitOps, CODEOWNERS, Bake, and Ansible refs for $OWNER/$REPO_LOWER"
  for f in gitops/argocd/*.yml gitops/argocd/platform/*.yml; do
    [ -f "$f" ] || continue
    sedi "s|https://github\.com/(__GH_OWNER__|[A-Za-z0-9._-]+)/jorvanta\.git|https://github.com/${REPO}.git|g" "$f"
  done
  sedi "s|@__GH_OWNER__|@${OWNER}|g; s|@Ashish-6-24|@${OWNER}|g" .github/CODEOWNERS
  sedi "s|github\.com/[^/]+/jorvanta|github.com/${OWNER}/${REPO_LOWER}|g" backend/docker-bake.hcl
  sedi "s|^(repo_url:[[:space:]]*).*|\1https://github.com/${REPO}.git|" ansible/group_vars/jorvanta.yml
  ok "Repository references updated"
fi

if [ -n "$DOCKERHUB" ]; then
  DOCKERHUB_LOWER="$(echo "$DOCKERHUB" | tr "[:upper:]" "[:lower:]")"
  [[ "$DOCKERHUB_LOWER" =~ ^[a-z0-9._-]+$ ]] || die "Invalid Docker Hub username: $DOCKERHUB"
  say "Setting Docker Hub repository -> ${DOCKERHUB_LOWER}/jorvanta-backend"
  sedi "s|(__DOCKERHUB_USER__|[a-z0-9._-]+)/jorvanta-backend|${DOCKERHUB_LOWER}/jorvanta-backend|g" helm/jorvanta/values.yaml
  sedi "s|(__DOCKERHUB_USER__|[a-z0-9._-]+)/jorvanta-backend|${DOCKERHUB_LOWER}/jorvanta-backend|g" helm/jorvanta/values-eks.yaml
  sedi "s|(__DOCKERHUB_USER__|[a-z0-9._-]+)/jorvanta-backend|${DOCKERHUB_LOWER}/jorvanta-backend|g" k8s/app/backend_rollout.yml
  sedi "s|(__DOCKERHUB_USER__|[a-z0-9._-]+)/jorvanta-backend|${DOCKERHUB_LOWER}/jorvanta-backend|g" backend/docker-bake.hcl
  ok "Docker Hub repository updated (remember to set GitHub var DOCKERHUB_USERNAME=${DOCKERHUB_LOWER} & secret DOCKERHUB_TOKEN)"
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
  sedi "s|__DOMAIN__|${DOMAIN}|g; s|(hostname:[[:space:]]*)[^[:space:]]*|\1${DOMAIN}|" helm/jorvanta/values.yaml
  sedi "s|^([[:space:]]*enabled:[[:space:]]*)false([[:space:]]*)$|\1true\2|" helm/jorvanta/values.yaml
  sedi "s|__DOMAIN__|${DOMAIN}|g" k8s/gateway-https/gateway.yml
  ok "Domain updated in helm/jorvanta/values.yaml and k8s/gateway-https/gateway.yml"
elif [ "$HTTP_ONLY" -eq 1 ]; then
  say "Configuring HTTP-only NLB mode (no domain / TLS disabled)"
  sedi "s|(hostname:[[:space:]]*)__DOMAIN__|\1\"\"|; s|(hostname:[[:space:]]*)[^[:space:]]+|\1\"\"|" helm/jorvanta/values.yaml
  sedi "s|^([[:space:]]*enabled:[[:space:]]*)true([[:space:]]*)$|\1false\2|" helm/jorvanta/values.yaml
  ok "Gateway set to HTTP-only in helm/jorvanta/values.yaml"
fi

if [ -n "$EMAIL" ]; then
  say "Setting Let's Encrypt email -> $EMAIL"
  sedi "s|__EMAIL__|${EMAIL}|g; s|(email:[[:space:]]*)[^[:space:]]+|\1${EMAIL}|" gitops/cert-manager/cluster-issuer.yml
  ok "Email updated in gitops/cert-manager/cluster-issuer.yml"
fi

echo
echo "Review changes with: git diff"
