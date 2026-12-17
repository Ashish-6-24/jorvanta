#!/usr/bin/env bash
# Populate Jorvanta AWS Secrets Manager JSON secrets created by terraform/secrets.tf.
# Usage:
#   ./scripts/set-secrets.sh              # interactive hidden prompts (double-confirmed)
#   ./scripts/set-secrets.sh --generate   # generate cryptographically random passwords
#   ./scripts/set-secrets.sh --force      # overwrite existing Secrets Manager values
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
for bin in aws jq openssl; do
  command -v "$bin" >/dev/null || die "Missing required CLI: $bin"
done
REGION="$(get_region)"
PLACEHOLDER="CHANGE_ME_OUT_OF_BAND"
get_secret_json() {
  aws secretsmanager get-secret-value --secret-id "$1" --region "$REGION" \
    --query SecretString --output text 2>/dev/null || true
}
secret_is_set() {
  local id="$1" json key
  shift
  json="$(get_secret_json "$id")"
  [ -n "$json" ] || return 1
  for key in "$@"; do
    jq -e --arg k "$key" --arg p "$PLACEHOLDER" \
      '.[$k] != null and .[$k] != "" and .[$k] != $p' >/dev/null 2>&1 <<<"$json" || return 1
  done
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
put_mysql_secret() {
  local json
  json="$(jq -n --arg root "$MYSQL_ROOT_PASSWORD" --arg app "$MYSQL_APP_PASSWORD" \
    --arg tls "$MYSQL_TLS_TRUSTSTORE_PASSWORD" \
    '{root_password: $root, app_password: $app, tls_truststore_password: $tls}')"
  aws secretsmanager put-secret-value --secret-id "jorvanta/mysql" --region "$REGION" \
    --secret-string "$json" >/dev/null
}
put_monitoring_secret() {
  local json
  json="$(jq -n --arg grafana "$GRAFANA_ADMIN_PASSWORD" '{grafana_password: $grafana}')"
  aws secretsmanager put-secret-value --secret-id "jorvanta/monitoring" --region "$REGION" \
    --secret-string "$json" >/dev/null
}
set_mysql_secret() {
  say "MySQL credentials (jorvanta/mysql)"
  if secret_is_set "jorvanta/mysql" root_password app_password tls_truststore_password && [ "$FORCE" -eq 0 ]; then
    ok "Already populated (pass --force to overwrite)"
    return 0
  fi
  printf -v MYSQL_TLS_TRUSTSTORE_PASSWORD "%s" "$(openssl rand -hex 16)"
  if [ "$GENERATE" -eq 1 ]; then
    printf -v MYSQL_ROOT_PASSWORD "%s" "$(openssl rand -hex 24)"
    printf -v MYSQL_APP_PASSWORD "%s" "$(openssl rand -hex 24)"
  else
    ask_secret MYSQL_ROOT_PASSWORD "MySQL root password"
    ask_secret MYSQL_APP_PASSWORD "MySQL app password"
  fi
  put_mysql_secret
  ok "Stored in Secrets Manager ($REGION)"
}
set_monitoring_secret() {
  say "Grafana admin password (jorvanta/monitoring)"
  if secret_is_set "jorvanta/monitoring" grafana_password && [ "$FORCE" -eq 0 ]; then
    ok "Already populated (pass --force to overwrite)"
    return 0
  fi
  if [ "$GENERATE" -eq 1 ]; then
    printf -v GRAFANA_ADMIN_PASSWORD "%s" "$(openssl rand -hex 16)"
  else
    ask_secret GRAFANA_ADMIN_PASSWORD "Grafana admin password"
  fi
  put_monitoring_secret
  ok "Stored in Secrets Manager ($REGION)"
}
set_mysql_secret
set_monitoring_secret
say "Done. Verify secret status:"
echo "  aws secretsmanager get-secret-value --secret-id jorvanta/mysql --region $REGION --query SecretString --output text"
echo "  aws secretsmanager get-secret-value --secret-id jorvanta/monitoring --region $REGION --query SecretString --output text"
