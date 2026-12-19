#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: teardown.sh [--yes] [--with-state]

Destroys the platform in a safe order:
  1. deletes the app and monitoring namespaces, so the load balancer controller
     removes the ALB and the EBS CSI driver removes the volumes
  2. waits until the ALB is gone
  3. terraform destroy of the platform stack
  4. with --with-state also destroys the remote state bucket

Exit codes: 0 destroyed, 1 wrong usage or missing tool, 2 a step failed, 4 not confirmed
USAGE
}

assume_yes="no"
with_state="no"
for arg in "$@"; do
  case "$arg" in
    -h | --help)
      usage
      exit 0
      ;;
    --yes) assume_yes="yes" ;;
    --with-state) with_state="yes" ;;
    *)
      usage >&2
      exit 1
      ;;
  esac
done

need aws terraform kubectl

if [[ "$assume_yes" != "yes" ]]; then
  read -r -p "This deletes the whole ${PREFIX} platform and all data. Type ${PREFIX} to continue: " answer
  [[ "$answer" == "$PREFIX" ]] || die 4 "not confirmed"
fi

if aws eks describe-cluster --region "$AWS_REGION" --name "$CLUSTER_NAME" >/dev/null 2>&1; then
  aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME" >/dev/null
  log "deleting app and monitoring namespaces (ingress, pods, volumes)"
  kubectl delete namespace "${PREFIX}-prod" "${PREFIX}-staging" "${PREFIX}-monitoring" --ignore-not-found --wait=true --timeout=15m
  log "waiting for the load balancer to be deleted"
  for _ in $(seq 1 60); do
    if ! aws elbv2 describe-load-balancers --region "$AWS_REGION" --names "${PREFIX}-alb" >/dev/null 2>&1; then
      break
    fi
    sleep 10
  done
  kubectl delete -k "${REPO_ROOT}/k8s/platform" --ignore-not-found --wait=false || true
fi

log "terraform destroy of the platform stack"
terraform -chdir="${REPO_ROOT}/terraform" init -input=false >/dev/null
terraform -chdir="${REPO_ROOT}/terraform" destroy -input=false -auto-approve

if [[ "$with_state" == "yes" ]]; then
  log "destroying the remote state bucket"
  terraform -chdir="${REPO_ROOT}/terraform/bootstrap" init -input=false >/dev/null
  terraform -chdir="${REPO_ROOT}/terraform/bootstrap" destroy -input=false -auto-approve
fi

log "teardown finished at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
