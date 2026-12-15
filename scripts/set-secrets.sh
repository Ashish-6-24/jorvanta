#!/usr/bin/env bash
# Populate Jorvanta AWS SSM SecureString parameters created by terraform/secrets.tf ($0/mo Standard tier).
# Usage:
#   ./scripts/set-secrets.sh              # interactive hidden prompts (double-confirmed)
#   ./scripts/set-secrets.sh --generate   # generate cryptographically random passwords
#   ./scripts/set-secrets.sh --force      # overwrite non-placeholder secrets already stored in SSM
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck source=scripts/lib.sh
. scripts/lib.sh

FORCE=0 GENERATE=0
for arg in "$@"; do
  case "$arg" in
    --force)    FORCE=1 ;;
    --generate) GENERATE=1 ;;
    -h|--help)  sed -n "2,6p" "$0"; exit 0 ;;
    *)          die "Unknown option: $arg" ;;
  esac
done

for bin in aws; do command -v "$bin" >/dev/null || die "Missing required CLI: $bin"; done
[ "$GENERATE" -eq 0 ] || command -v openssl >/dev/null || die "Missing required CLI for --generate: openssl"

REGION="$(get_region)"
PLACEHOLDER="CHANGE_ME_OUT_OF_BAND"

param_is_set() {
  local val
  val="$(aws ssm get-parameter --name "$1" --with-decryption --region "$REGION" \
    --query "Parameter.Value" --output text 2>/dev/null || true)"
  [ -n "$val" ] && [ "$val" != "$PLACEHOLDER" ]
}

put_param() {
  aws ssm put-parameter --name "$1" --type SecureString --tier Standard \
    --value "$2" --overwrite --region "$REGION" >/dev/null
}

ask_secret() {
  local var="$1" prompt="$2" a b
  if [ -n "${!var:-}" ]; then return 0; fi
  [ -t 0 ] || die "$var is unset and stdin is not interactive (pass --generate or export $var)"
  while :; do
    read -r -s -p "  $prompt: " a; echo
    read -r -s -p "  $prompt (confirm): " b; echo
    [ -n "$a" ] || { warn "Value cannot be empty"; continue; }
    [ "$a" = "$b" ] && break
    warn "Entries do not match; retry"
  done
  printf -v "$var" "%s" "$a"
}

set_ssm_secret() {
  local param="$1" var="$2" label="$3" bytes="$4"
  say "$label ($param)"
  if param_is_set "$param" && [ "$FORCE" -eq 0 ]; then
    ok "Already populated (pass --force to overwrite)"
    return 0
  fi
  if [ "$GENERATE" -eq 1 ]; then
    printf -v "$var" "%s" "$(openssl rand -hex "$bytes")"
  else
    ask_secret "$var" "$label"
  fi
  put_param "$param" "${!var}"
  ok "Stored in SSM ($REGION)"
}

set_ssm_secret "/jorvanta/mysql/root-password" MYSQL_ROOT_PASSWORD "MySQL root password" 24
set_ssm_secret "/jorvanta/mysql/app-password" MYSQL_APP_PASSWORD "MySQL app password" 24
set_ssm_secret "/jorvanta/monitoring/grafana-password" GRAFANA_ADMIN_PASSWORD "Grafana admin password" 16

say "Done. Verify parameter status:"
echo "  aws ssm get-parameters --names /jorvanta/mysql/root-password /jorvanta/mysql/app-password /jorvanta/monitoring/grafana-password --region $REGION --query \"Parameters[].{Name:Name,Version:Version}\" --output table"
