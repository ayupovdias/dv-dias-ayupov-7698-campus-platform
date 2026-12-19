#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: rollback.sh <prod|staging> [image-tag]

Without a tag: kubectl rollout undo to the previous ReplicaSet of the app.
With a tag:    deploys that older image tag again (for example v1.1.0).

Exit codes: 0 rolled back and ready, 1 wrong usage or missing tool, 3 rollout failed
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

env="$1"
tag="${2:-}"
ns="$(namespace_for "$env")"
need kubectl

if [[ -n "$tag" ]]; then
  log "rolling back ${ns} by deploying tag ${tag}"
  exec bash "${REPO_ROOT}/ops/deploy.sh" "$env" "$tag"
fi

log "history of deployment/${PREFIX}-app in ${ns}"
kubectl -n "$ns" rollout history "deployment/${PREFIX}-app"
log "rolling back to the previous revision"
kubectl -n "$ns" rollout undo "deployment/${PREFIX}-app"
kubectl -n "$ns" rollout status "deployment/${PREFIX}-app" --timeout=10m || die 3 "rollback rollout failed"
kubectl -n "$ns" get deployment "${PREFIX}-app" -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
log "rollback finished"
