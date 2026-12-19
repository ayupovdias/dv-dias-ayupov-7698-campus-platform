#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: node-drill.sh [node-name]

Node failure drill for the 2-node EKS cluster:
  1. shows which node runs which app and database pod
  2. cordons and drains one node (default: a node with app pods but without PostgreSQL)
  3. waits until the app has all replicas ready on the other node
  4. uncordons the node again

Run ops/zero-downtime-check.sh against the ALB in a second terminal at the same time.
Exit codes: 0 drill passed, 1 wrong usage or missing tool, 2 pods did not recover
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
need kubectl

ns="$(namespace_for prod)"
show() {
  kubectl get nodes -o wide
  kubectl -n "$ns" get pods -o wide -l "app.kubernetes.io/part-of=${PREFIX}"
}

log "before the drill"
show

db_node="$(kubectl -n "$ns" get pods -l "app.kubernetes.io/name=${PREFIX}-postgres" -o jsonpath='{.items[0].spec.nodeName}')"
node="${1:-}"
if [[ -z "$node" ]]; then
  node="$(kubectl -n "$ns" get pods -l "app.kubernetes.io/name=${PREFIX}-app" -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' |
    grep -v -x -F "${db_node:-none}" | sort | uniq -c | sort -rn | awk 'NR==1 {print $2}' || true)"
fi
[[ -n "$node" ]] || die 1 "no node with an app pod and without the database; pass a node name"
if [[ "$node" == "$db_node" ]]; then
  log "note: ${node} runs PostgreSQL; the database moves too and the app is not ready for about one minute"
fi

log "cordon and drain ${node}"
kubectl cordon "$node"
kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=10m

log "waiting for the app and the database"
kubectl -n "$ns" rollout status "deployment/${PREFIX}-app" --timeout=10m || die 2 "app did not recover"
kubectl -n "$ns" rollout status "statefulset/${PREFIX}-postgres" --timeout=10m || die 2 "database did not recover"

log "after the drain: every pod runs on the other node"
show

log "uncordon ${node}"
kubectl uncordon "$node"
log "drill finished"
