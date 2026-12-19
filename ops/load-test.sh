#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: load-test.sh <base-url> [seconds] [concurrency]

Sends many GET /api/exhibitions requests so the HorizontalPodAutoscaler
(target 60% CPU) adds pods. Uses "hey" if it is installed (sudo apt install hey),
otherwise parallel curl loops. Watch the result with:
  kubectl -n dv-dias-ayupov-7698-prod get hpa,pods -w

Defaults: 180 seconds, 50 parallel clients.
Exit codes: 0 finished, 1 wrong usage or curl is missing
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -ge 1 && $# -le 3 ]] || {
  usage >&2
  exit 1
}

base_url="${1%/}"
seconds="${2:-180}"
concurrency="${3:-50}"
[[ "$seconds" =~ ^[0-9]+$ && "$concurrency" =~ ^[0-9]+$ ]] || {
  echo "seconds and concurrency must be numbers" >&2
  exit 1
}

if command -v hey >/dev/null 2>&1; then
  hey -z "${seconds}s" -c "$concurrency" "${base_url}/api/exhibitions?limit=50"
  exit 0
fi

command -v curl >/dev/null 2>&1 || {
  echo "curl is not installed" >&2
  exit 1
}

end_time=$(($(date +%s) + seconds))
export base_url end_time
echo "running ${concurrency} curl loops for ${seconds}s against ${base_url}"
seq 1 "$concurrency" | xargs -P "$concurrency" -I{} bash -c '
  ok=0
  bad=0
  while [ "$(date +%s)" -lt "$end_time" ]; do
    code="$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "${base_url}/api/exhibitions?limit=50" || true)"
    if [ "$code" = "200" ]; then ok=$((ok + 1)); else bad=$((bad + 1)); fi
  done
  echo "client {}: ${ok} ok, ${bad} failed"
'
