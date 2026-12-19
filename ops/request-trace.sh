#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: request-trace.sh <base-url> [request-id]

Creates one exhibition with the header X-Request-ID, waits for Fluent Bit to ship
the logs, then runs a CloudWatch Logs Insights query that follows this request_id
through the container logs.

Exit codes: 0 log lines found, 1 wrong usage or missing tool, 2 request failed, 3 no log lines found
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
request_id="${2:-trace-$(date -u +%Y%m%d%H%M%S)}"
log_group="/${PREFIX}/eks/containers"
need aws curl

log "sending POST /api/exhibitions with X-Request-ID: ${request_id}"
curl -fsS -X POST "${base_url}/api/exhibitions" \
  -H "X-Request-ID: ${request_id}" \
  -H 'content-type: application/json' \
  -d '{"title":"Request trace demo","artist":"Dias Aiupov","venue":"Logging hall"}' || die 2 "request failed"
echo

query="fields @timestamp, kubernetes.namespace_name, kubernetes.pod_name, level, msg, method, path, status, duration_ms, exhibition_id
| filter request_id = '${request_id}'
| sort @timestamp asc"

log "Logs Insights query on ${log_group}:"
echo "$query"

for attempt in 1 2 3 4 5 6; do
  sleep 15
  start_time=$(($(date +%s) - 1800))
  query_id="$(aws logs start-query --region "$AWS_REGION" --log-group-name "$log_group" \
    --start-time "$start_time" --end-time "$(($(date +%s) + 60))" \
    --query-string "$query" --query queryId --output text)"
  status="Running"
  while [[ "$status" == "Running" || "$status" == "Scheduled" ]]; do
    sleep 2
    status="$(aws logs get-query-results --region "$AWS_REGION" --query-id "$query_id" --query status --output text)"
  done
  count="$(aws logs get-query-results --region "$AWS_REGION" --query-id "$query_id" --query 'length(results)' --output text)"
  if [[ "$count" -gt 0 ]]; then
    aws logs get-query-results --region "$AWS_REGION" --query-id "$query_id" \
      --query 'results[*][?field!=`@ptr`].[field,value]' --output table
    log "found ${count} log line(s) for request_id ${request_id}"
    exit 0
  fi
  log "no log lines yet (attempt ${attempt}/6)"
done
die 3 "no log lines for request_id ${request_id}"
