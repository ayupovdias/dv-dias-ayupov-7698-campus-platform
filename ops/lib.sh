#!/usr/bin/env bash
set -euo pipefail

PREFIX="${PREFIX:-dv-dias-ayupov-7698}"
AWS_REGION="${AWS_REGION:-us-east-1}"
CLUSTER_NAME="${CLUSTER_NAME:-${PREFIX}-eks}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PREFIX AWS_REGION CLUSTER_NAME REPO_ROOT

log() {
  printf '%s %s: %s\n' "$(date -u +%H:%M:%S)" "$(basename "$0")" "$*"
}

die() {
  local code="$1"
  shift
  printf '%s: ERROR: %s\n' "$(basename "$0")" "$*" >&2
  exit "$code"
}

need() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || die 1 "$tool is not installed"
  done
}

namespace_for() {
  case "$1" in
    prod | staging) printf '%s-%s' "$PREFIX" "$1" ;;
    *) die 1 "environment must be prod or staging, got '$1'" ;;
  esac
}

ecr_registry() {
  local account
  account="$(aws sts get-caller-identity --query Account --output text)" || die 1 "cannot call AWS STS, check your credentials"
  printf '%s.dkr.ecr.%s.amazonaws.com' "$account" "$AWS_REGION"
}

ingress_url() {
  local host
  host="$(kubectl -n "$(namespace_for prod)" get ingress "${PREFIX}-app" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  [[ -n "$host" ]] || die 2 "the prod ingress has no load balancer address yet"
  printf 'http://%s' "$host"
}
