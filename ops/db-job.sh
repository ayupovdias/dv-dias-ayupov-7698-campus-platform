#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: db-job.sh backup
       db-job.sh restore <s3-key|latest>

Runs the prod backup CronJob now, or a restore Job made from the same template.
The Job uses the ops image, the backup service account (EKS Pod Identity for S3)
and the admin password from the Kubernetes Secret. It waits and prints the logs.

Exit codes: 0 job succeeded, 1 wrong usage or missing tool, 2 job failed
USAGE
}

action="${1:-}"
case "$action" in
  -h | --help)
    usage
    exit 0
    ;;
  backup) [[ $# -eq 1 ]] || {
    usage >&2
    exit 1
  } ;;
  restore) [[ $# -eq 2 ]] || {
    usage >&2
    exit 1
  } ;;
  *)
    usage >&2
    exit 1
    ;;
esac

need kubectl
ns="$(namespace_for prod)"
job="${PREFIX}-${action}-$(date -u +%Y%m%d%H%M%S)"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

kubectl -n "$ns" create job "$job" --from="cronjob/${PREFIX}-backup" --dry-run=client -o yaml >"${workdir}/job.yaml"

if [[ "$action" == "restore" ]]; then
  key="$2"
  kubectl patch --local -f "${workdir}/job.yaml" --type=json -o yaml -p "[
    {\"op\": \"replace\", \"path\": \"/spec/template/spec/containers/0/command\", \"value\": [\"restore.sh\"]},
    {\"op\": \"add\", \"path\": \"/spec/template/spec/containers/0/args\", \"value\": [\"${key}\", \"--yes\"]},
    {\"op\": \"replace\", \"path\": \"/spec/backoffLimit\", \"value\": 0}
  ]" >"${workdir}/restore.yaml"
  mv "${workdir}/restore.yaml" "${workdir}/job.yaml"
fi

log "starting job ${job} in ${ns}"
kubectl -n "$ns" apply -f "${workdir}/job.yaml" >/dev/null

state="timeout"
for _ in $(seq 1 180); do
  complete="$(kubectl -n "$ns" get job "$job" -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}')"
  failed="$(kubectl -n "$ns" get job "$job" -o jsonpath='{.status.conditions[?(@.type=="Failed")].status}')"
  if [[ "$complete" == "True" ]]; then
    state="complete"
    break
  fi
  if [[ "$failed" == "True" ]]; then
    state="failed"
    break
  fi
  sleep 5
done

kubectl -n "$ns" logs "job/${job}" || true
[[ "$state" == "complete" ]] || die 2 "job ${job} ended with state ${state}"
log "job ${job} succeeded"
