#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: backup.sh [-h|--help]

Makes a compressed dump of one PostgreSQL database (pg_dump custom format)
and uploads it to Amazon S3. It runs in the backup CronJob every day at 04:45 UTC.

Environment:
  PGHOST PGPORT PGDATABASE PGUSER   database connection (libpq variables)
  PGPASSWORD or PGPASSWORD_FILE     password of PGUSER
  BACKUP_BUCKET                     S3 bucket, for example dv-dias-ayupov-7698-backups
  BACKUP_PREFIX                     key prefix, default postgres/<database>

Exit codes:
  0  backup is in S3
  1  wrong usage or missing setting
  2  pg_dump failed or the dump is broken
  3  upload to S3 failed
USAGE
}

log() {
  printf '%s backup.sh: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

fail() {
  local code="$1"
  shift
  log "ERROR: $*" >&2
  exit "$code"
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  "") ;;
  *)
    usage >&2
    exit 1
    ;;
esac

for tool in pg_dump pg_restore aws; do
  command -v "$tool" >/dev/null 2>&1 || fail 1 "$tool is not installed"
done

for var in PGHOST PGDATABASE PGUSER BACKUP_BUCKET; do
  [[ -n "${!var:-}" ]] || fail 1 "$var is not set"
done

if [[ -n "${PGPASSWORD_FILE:-}" ]]; then
  [[ -r "$PGPASSWORD_FILE" ]] || fail 1 "cannot read $PGPASSWORD_FILE"
  PGPASSWORD="$(cat "$PGPASSWORD_FILE")"
  export PGPASSWORD
fi
[[ -n "${PGPASSWORD:-}" ]] || fail 1 "PGPASSWORD or PGPASSWORD_FILE is required"

prefix="${BACKUP_PREFIX:-postgres/${PGDATABASE}}"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
dump="${workdir}/${PGDATABASE}-${stamp}.dump"
key="${prefix}/${PGDATABASE}-${stamp}.dump"

log "dumping database ${PGDATABASE} from ${PGHOST}:${PGPORT:-5432} as ${PGUSER}"
pg_dump --format=custom --compress=6 --no-password --file="$dump" || fail 2 "pg_dump failed"

size="$(wc -c <"$dump" | tr -d ' ')"
[[ "$size" -gt 0 ]] || fail 2 "dump file is empty"
pg_restore --list "$dump" >/dev/null || fail 2 "pg_restore cannot read the dump"

log "uploading ${size} bytes to s3://${BACKUP_BUCKET}/${key}"
aws s3 cp --only-show-errors "$dump" "s3://${BACKUP_BUCKET}/${key}" || fail 3 "upload to S3 failed"
aws s3api head-object --bucket "$BACKUP_BUCKET" --key "$key" >/dev/null || fail 3 "uploaded object was not found"

log "done: s3://${BACKUP_BUCKET}/${key}"
