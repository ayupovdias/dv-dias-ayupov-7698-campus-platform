#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: db-privileges-check.sh <prod|staging>

Proves least privilege and the password policy inside PostgreSQL:
  app_ro can SELECT but cannot INSERT
  app_rw can INSERT and DELETE but cannot DROP TABLE
  passwordcheck rejects a short password and a password without digits

Exit codes: 0 all checks passed, 1 wrong usage or missing tool, 2 a check failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -eq 1 ]] || {
  usage >&2
  exit 1
}

ns="$(namespace_for "$1")"
need kubectl

kubectl -n "$ns" exec -i "statefulset/${PREFIX}-postgres" -c postgres -- bash -s <<'CHECKS' || die 2 "a privilege or policy check failed"
set -euo pipefail
export PGDATABASE=campus
ro_password="$(cat /run/secrets/db/app-ro-password)"
rw_password="$(cat /run/secrets/db/app-rw-password)"

run() {
  local user="$1" password="$2" sql="$3" host="127.0.0.1"
  [[ "$user" == "postgres" ]] && host="/var/run/postgresql"
  PGPASSWORD="$password" psql -h "$host" -v ON_ERROR_STOP=1 -X -q -U "$user" -c "$sql" 2>&1
}

expect_ok() {
  echo "+ $1: $3"
  run "$1" "$2" "$3" || {
    echo "FAIL: expected success"
    exit 1
  }
}

expect_denied() {
  local output
  echo "+ $1: $3"
  if output="$(run "$1" "$2" "$3")"; then
    echo "FAIL: expected an error"
    exit 1
  fi
  if [[ "$output" != *"$4"* ]]; then
    echo "FAIL: unexpected error: ${output}"
    exit 1
  fi
  echo "  denied as expected: ${output}"
}

expect_ok app_ro "$ro_password" "SELECT current_user, count(*) AS exhibitions FROM exhibitions;"
expect_denied app_ro "$ro_password" "INSERT INTO exhibitions (title) VALUES ('should fail');" "permission denied"
expect_ok app_rw "$rw_password" "INSERT INTO exhibitions (title, artist, venue, description, created_at) VALUES ('Privilege test', 'check', 'check', '', now()) RETURNING id;"
expect_ok app_rw "$rw_password" "DELETE FROM exhibitions WHERE title = 'Privilege test';"
expect_denied app_rw "$rw_password" "DROP TABLE exhibitions;" "must be owner"

expect_ok postgres "" "SHOW passwordcheck.min_password_length;"
expect_denied postgres "" "CREATE ROLE dv_policy_probe LOGIN PASSWORD 'Short2026';" "too short"
expect_denied postgres "" "CREATE ROLE dv_policy_probe LOGIN PASSWORD 'OnlyLettersInThisPassword';" "nonletters"
expect_ok postgres "" "CREATE ROLE dv_policy_probe LOGIN PASSWORD 'GalleryOpening2026Spring'; DROP ROLE dv_policy_probe;"
echo "ALL CHECKS PASSED"
CHECKS
