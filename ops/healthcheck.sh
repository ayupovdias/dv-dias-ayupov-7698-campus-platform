#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: healthcheck.sh <base-url> [--retries N] [--delay SECONDS]

Checks the Art Exhibitions service:
  GET /healthz  must answer 200 with "ok"          (liveness)
  GET /readyz   must answer 200 with "ready":true  (database and storage)
  GET /info     is printed to show version and git sha

Example:
  ops/healthcheck.sh http://dv-dias-ayupov-7698-alb-123.us-east-1.elb.amazonaws.com

Exit codes:
  0  service is healthy
  1  wrong usage or curl is missing
  2  liveness check failed
  3  readiness check failed
USAGE
}

base_url=""
retries=10
delay=6

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --retries)
      retries="${2:-}"
      shift 2
      ;;
    --delay)
      delay="${2:-}"
      shift 2
      ;;
    -*)
      usage >&2
      exit 1
      ;;
    *)
      base_url="${1%/}"
      shift
      ;;
  esac
done

[[ -n "$base_url" ]] || {
  usage >&2
  exit 1
}
[[ "$retries" =~ ^[0-9]+$ && "$delay" =~ ^[0-9]+$ ]] || {
  echo "healthcheck.sh: --retries and --delay must be numbers" >&2
  exit 1
}
command -v curl >/dev/null 2>&1 || {
  echo "healthcheck.sh: curl is not installed" >&2
  exit 1
}

check() {
  local path="$1" expected="$2" body attempt
  for ((attempt = 1; attempt <= retries; attempt++)); do
    if body="$(curl -fsS --max-time 5 "${base_url}${path}" 2>/dev/null)" && grep -Eq "$expected" <<<"$body"; then
      echo "OK   ${path} -> ${body}"
      return 0
    fi
    echo "WAIT ${path} (attempt ${attempt}/${retries})"
    sleep "$delay"
  done
  echo "FAIL ${path}" >&2
  return 1
}

check /healthz '"status": *"ok"' || exit 2
check /readyz '"ready": *true' || exit 3
echo "INFO $(curl -fsS --max-time 5 "${base_url}/info" || echo unavailable)"
