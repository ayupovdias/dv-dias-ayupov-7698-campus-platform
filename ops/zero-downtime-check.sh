#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: zero-downtime-check.sh <base-url> [seconds]

Sends one request every 0.2 seconds to GET /api/exhibitions and counts the answers.
Start it, then in a second terminal run a rolling update, a rollback or a node drain.
At the end it prints how many requests failed. Zero failed requests is the goal.

Default: 120 seconds.
Exit codes: 0 no failed requests, 1 wrong usage, 2 some requests failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -ge 1 && $# -le 2 ]] || {
  usage >&2
  exit 1
}

base_url="${1%/}"
seconds="${2:-120}"
[[ "$seconds" =~ ^[0-9]+$ ]] || {
  echo "seconds must be a number" >&2
  exit 1
}
command -v curl >/dev/null 2>&1 || {
  echo "curl is not installed" >&2
  exit 1
}

end_time=$(($(date +%s) + seconds))
total=0
failed=0
declare -A hosts=()

while [[ "$(date +%s)" -lt "$end_time" ]]; do
  total=$((total + 1))
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "${base_url}/api/exhibitions?limit=1" || true)"
  if [[ "$code" != "200" ]]; then
    failed=$((failed + 1))
    echo "$(date -u +%H:%M:%S) request ${total} failed with status ${code}"
  fi
  if ((total % 25 == 0)); then
    host="$(curl -s --max-time 3 "${base_url}/info" | sed -n 's/.*"hostname":"\([^"]*\)".*/\1/p' || true)"
    [[ -n "$host" ]] && hosts["$host"]=1
    echo "$(date -u +%H:%M:%S) sent ${total}, failed ${failed}, last pod ${host:-unknown}"
  fi
  sleep 0.2
done

echo "summary: ${total} requests, ${failed} failed, pods seen: ${!hosts[*]}"
[[ "$failed" -eq 0 ]] || exit 2
