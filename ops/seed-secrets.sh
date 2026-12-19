#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: seed-secrets.sh [--force]

Writes random values into the AWS Secrets Manager placeholders created by Terraform:
  <prefix>/prod/postgres  <prefix>/staging/postgres   postgres, admin, app_rw, app_ro passwords
  <prefix>/prod/app       <prefix>/staging/app        SECRET_KEY (48 characters)
  <prefix>/monitoring/grafana                         Grafana admin user and password

Passwords have 24 characters with upper case, lower case and digits.
This passes the variant policy (minimum 16, symbol not required) and PostgreSQL passwordcheck.
A secret that already has a value is skipped. Use --force only on a fresh platform,
because the database keeps the old passwords. To change one password use rotate-db-password.sh.

Exit codes: 0 done, 1 wrong usage or missing tool, 2 AWS call failed
USAGE
}

force="false"
case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --force) force="true" ;;
  "") ;;
  *)
    usage >&2
    exit 1
    ;;
esac

need aws openssl

random_string() {
  local length="$1" candidate
  while :; do
    candidate="$(openssl rand -base64 96 | tr -dc 'A-Za-z0-9')"
    candidate="${candidate:0:length}"
    if [[ ${#candidate} -eq $length && "$candidate" =~ [A-Z] && "$candidate" =~ [a-z] && "$candidate" =~ [0-9] ]]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
}

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
chmod 700 "$workdir"

put_secret() {
  local name="$1" value="$2" file="${workdir}/value.json"
  if [[ "$force" != "true" ]] && aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "$name" \
    --query VersionId --output text >/dev/null 2>&1; then
    log "skip ${name}: it already has a value"
    return 0
  fi
  printf '%s' "$value" >"$file"
  aws secretsmanager put-secret-value --region "$AWS_REGION" --secret-id "$name" \
    --secret-string "file://${file}" >/dev/null || die 2 "cannot write ${name}"
  rm -f "$file"
  log "set  ${name}"
}

for env in prod staging; do
  put_secret "${PREFIX}/${env}/postgres" "$(printf '{"postgres_password":"%s","admin_password":"%s","app_rw_password":"%s","app_ro_password":"%s"}' \
    "$(random_string 24)" "$(random_string 24)" "$(random_string 24)" "$(random_string 24)")"
  put_secret "${PREFIX}/${env}/app" "$(printf '{"secret_key":"%s"}' "$(random_string 48)")"
done

put_secret "${PREFIX}/monitoring/grafana" "$(printf '{"admin_user":"admin","admin_password":"%s"}' "$(random_string 24)")"

log "secrets are ready; values are never printed"
