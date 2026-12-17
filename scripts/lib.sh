#!/usr/bin/env bash
# Shared helpers for operational scripts in scripts/. Sourced, never executed directly.

say()  { printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }
ok()   { printf "\033[1;32m  OK: %s\033[0m\n" "$*"; }
warn() { printf "\033[1;33m  WARN: %s\033[0m\n" "$*"; }
die()  { printf "\033[1;31m  ERROR: %s\033[0m\n" "$*" >&2; exit 1; }

# tfvar <name> [fallback]: read TF_VAR_<name> or a scalar from terraform/terraform.tfvars.
tfvar() {
  local env="TF_VAR_$1" v
  if [ -n "${!env:-}" ]; then echo "${!env}"; return; fi
  v="$(grep -E "^[[:space:]]*$1[[:space:]]*=" "$ROOT/terraform/terraform.tfvars" 2>/dev/null \
        | head -1 | sed -E "s/^[^=]*=[[:space:]]*\"?([^\"#]*)\"?.*/\1/" | tr -d "[:space:]")"
  echo "${v:-${2:-}}"
}

# wait_for <namespace> <resource> [seconds]: poll until the Kubernetes object exists.
wait_for() {
  local ns="$1" res="$2" limit="${3:-600}" waited=0
  until kubectl -n "$ns" get "$res" >/dev/null 2>&1; do
    [ "$waited" -ge "$limit" ] && return 1
    sleep 10
    waited=$((waited + 10))
  done
}

# normalize_repo <url>: convert HTTPS or SSH GitHub remote to lowercase owner/repo without .git.
normalize_repo() {
  sed -E "s#^(https?://|git@)##; s#^github\.com:#github.com/#; s#\.git$##; s#/$##" <<<"$1" \
    | tr "[:upper:]" "[:lower:]"
}

# get_region: resolve AWS region from env, terraform outputs, or terraform.tfvars without hidden fallback.
get_region() {
  local r="${REGION:-${TF_VAR_aws_region:-}}"
  if [ -z "$r" ]; then
    r="$(terraform -chdir="$ROOT/terraform" output -raw aws_region 2>/dev/null || true)"
  fi
  if [ -z "$r" ]; then
    r="$(tfvar aws_region)"
  fi
  [ -n "$r" ] || die "AWS region not found: set aws_region in terraform/terraform.tfvars or export TF_VAR_aws_region"
  [[ "$r" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]+$ ]] || die "Invalid AWS region: $r"
  echo "$r"
}
