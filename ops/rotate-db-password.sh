#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: rotate-db-password.sh <prod|staging> <app_rw|app_ro|admin>

Rotates one database password and proves the app still works:
  1. makes a new 24 character password
  2. ALTER ROLE ... PASSWORD inside PostgreSQL (passwordcheck validates it)
  3. writes the new value to AWS Secrets Manager
  4. forces External Secrets Operator to sync the Kubernetes Secret
  5. restarts the pods that use this role and waits until they are ready

Exit codes: 0 rotated, 1 wrong usage or missing tool, 2 AWS or Kubernetes step failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -eq 2 ]] || {
  usage >&2
  exit 1
}

env="$1"
role="$2"
ns="$(namespace_for "$env")"
case "$role" in
  app_rw)
    field="app_rw_password"
    secret_key="app-rw-password"
    restart="deployment/${PREFIX}-app"
    ;;
  app_ro)
    field="app_ro_password"
    secret_key="app-ro-password"
    restart="deployment/${PREFIX}-postgres-exporter"
    ;;
  admin)
    field="admin_password"
    secret_key="admin-password"
    restart="deployment/${PREFIX}-app"
    ;;
  *) die 1 "role must be app_rw, app_ro or admin" ;;
esac

need aws kubectl python3 openssl base64

secret_id="${PREFIX}/${env}/postgres"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
chmod 700 "$workdir"

new_password=""
while :; do
  new_password="$(openssl rand -base64 96 | tr -dc 'A-Za-z0-9')"
  new_password="${new_password:0:24}"
  [[ ${#new_password} -eq 24 && "$new_password" =~ [A-Z] && "$new_password" =~ [a-z] && "$new_password" =~ [0-9] ]] && break
done

log "reading ${secret_id}"
aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "$secret_id" \
  --query SecretString --output text >"${workdir}/current.json" || die 2 "cannot read ${secret_id}"

FIELD="$field" NEW_PASSWORD="$new_password" python3 - "${workdir}/current.json" "${workdir}/new.json" <<'PY'
import json
import os
import sys

with open(sys.argv[1], encoding="utf-8") as src:
    data = json.load(src)
data[os.environ["FIELD"]] = os.environ["NEW_PASSWORD"]
with open(sys.argv[2], "w", encoding="utf-8") as dst:
    json.dump(data, dst)
PY

log "changing the password of ${role} in PostgreSQL (${ns})"
printf "ALTER ROLE %s PASSWORD '%s';\n" "$role" "$new_password" |
  kubectl -n "$ns" exec -i "statefulset/${PREFIX}-postgres" -c postgres -- \
    psql -v ON_ERROR_STOP=1 -q -U postgres -d campus >/dev/null || die 2 "ALTER ROLE failed"

log "writing the new value to Secrets Manager"
aws secretsmanager put-secret-value --region "$AWS_REGION" --secret-id "$secret_id" \
  --secret-string "file://${workdir}/new.json" >/dev/null || die 2 "cannot write ${secret_id}"

log "asking External Secrets Operator to sync now"
kubectl -n "$ns" annotate externalsecret "${PREFIX}-db" "force-sync=$(date +%s)" --overwrite >/dev/null

for _ in $(seq 1 60); do
  current="$(kubectl -n "$ns" get secret "${PREFIX}-db" -o "jsonpath={.data.${secret_key}}" | base64 -d)"
  [[ "$current" == "$new_password" ]] && break
  sleep 2
done
[[ "$current" == "$new_password" ]] || die 2 "the Kubernetes Secret did not change in 2 minutes"
log "Kubernetes Secret ${PREFIX}-db has the new value"

log "restarting ${restart}"
kubectl -n "$ns" rollout restart "$restart" >/dev/null
kubectl -n "$ns" rollout status "$restart" --timeout=5m

log "rotation of ${role} in ${env} finished; pods are ready with the new password"
