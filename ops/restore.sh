#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: restore.sh <s3-key|latest> [--yes]

Downloads a backup made by backup.sh from Amazon S3 and restores it into
PGDATABASE with pg_restore --clean --if-exists --single-transaction.
Tables in the backup are dropped and created again.

Arguments:
  s3-key   full object key, for example postgres/prod/campus-20261220T044500Z.dump
  latest   the newest object under BACKUP_PREFIX
  --yes    do not ask for confirmation (also CONFIRM=yes)

Environment:
  PGHOST PGPORT PGDATABASE PGUSER   database connection (libpq variables)
  PGPASSWORD or PGPASSWORD_FILE     password of PGUSER (the admin role owns the tables)
  BACKUP_BUCKET                     S3 bucket with the backups
  BACKUP_PREFIX                     key prefix, default postgres/<database>

Exit codes:
  0  restore finished
  1  wrong usage or missing setting
  2  backup not found or download failed
  3  pg_restore failed, nothing was changed
  4  restore was not confirmed
USAGE
}

log() {
  printf '%s restore.sh: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

fail() {
  local code="$1"
  shift
  log "ERROR: $*" >&2
  exit "$code"
}

target=""
assume_yes="${CONFIRM:-no}"
for arg in "$@"; do
  case "$arg" in
    -h | --help)
      usage
      exit 0
      ;;
    -y | --yes) assume_yes="yes" ;;
    -*)
      usage >&2
      exit 1
      ;;
    *)
      [[ -z "$target" ]] || {
        usage >&2
        exit 1
      }
      target="$arg"
      ;;
  esac
done
[[ -n "$target" ]] || {
  usage >&2
  exit 1
}

for tool in pg_restore aws; do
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

if [[ "$target" == "latest" ]]; then
  key="$(aws s3api list-objects-v2 --bucket "$BACKUP_BUCKET" --prefix "${prefix}/" \
    --query 'sort_by(Contents, &LastModified)[-1].Key' --output text)" || fail 2 "cannot list s3://${BACKUP_BUCKET}/${prefix}/"
  [[ -n "$key" && "$key" != "None" ]] || fail 2 "no backups under s3://${BACKUP_BUCKET}/${prefix}/"
else
  key="$target"
fi

if [[ "$assume_yes" != "yes" ]]; then
  [[ -t 0 ]] || fail 4 "not confirmed: run with --yes or CONFIRM=yes"
  read -r -p "Restore s3://${BACKUP_BUCKET}/${key} into ${PGDATABASE} on ${PGHOST}? Type yes: " answer
  [[ "$answer" == "yes" ]] || fail 4 "not confirmed"
fi

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
dump="${workdir}/restore.dump"

log "downloading s3://${BACKUP_BUCKET}/${key}"
aws s3 cp --only-show-errors "s3://${BACKUP_BUCKET}/${key}" "$dump" || fail 2 "download failed"
pg_restore --list "$dump" >/dev/null || fail 3 "the file is not a valid pg_dump archive"

log "restoring into ${PGDATABASE} on ${PGHOST}:${PGPORT:-5432} as ${PGUSER}"
pg_restore --clean --if-exists --single-transaction --exit-on-error --no-password \
  --dbname="$PGDATABASE" "$dump" || fail 3 "pg_restore failed, the transaction was rolled back"

log "done: restored ${key}"
