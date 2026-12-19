#!/usr/bin/env bash
set -euo pipefail

for name in admin-password app-rw-password app-ro-password; do
  if [[ ! -s "/run/secrets/db/${name}" ]]; then
    echo "10-roles.sh: /run/secrets/db/${name} is missing or empty" >&2
    exit 1
  fi
done

psql -v ON_ERROR_STOP=1 \
  --username "${POSTGRES_USER}" \
  --dbname "${POSTGRES_DB}" \
  --file /opt/campus-sql/roles.sql

echo "10-roles.sh: roles admin, app_rw and app_ro are ready"
