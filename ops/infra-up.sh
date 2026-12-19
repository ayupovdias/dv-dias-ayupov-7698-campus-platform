#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: infra-up.sh

Builds the whole platform from zero with Terraform:
  1. terraform/bootstrap  S3 bucket for the remote state
  2. terraform            VPC and EKS first, then everything else
  3. kubeconfig, secret values, platform manifests (k8s/platform)

AWS credentials must be exported (AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_DEFAULT_REGION).
After this, run the CD workflow (or ops/deploy.sh) to deploy the app.

Exit codes: 0 platform is up, 1 missing tool or credentials, 2 a step failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}

need aws terraform kubectl openssl
aws sts get-caller-identity --query Arn --output text >/dev/null || die 1 "AWS credentials are not set"

log "step 1/5: remote state bucket"
terraform -chdir="${REPO_ROOT}/terraform/bootstrap" init -input=false
terraform -chdir="${REPO_ROOT}/terraform/bootstrap" apply -input=false -auto-approve

log "step 2/5: network and EKS cluster"
terraform -chdir="${REPO_ROOT}/terraform" init -input=false

if ! terraform -chdir="${REPO_ROOT}/terraform" state list 2>/dev/null | grep -q 'aws_iam_openid_connect_provider.github'; then
  existing="$(aws iam list-open-id-connect-providers \
    --query "OpenIDConnectProviderList[?contains(Arn, 'token.actions.githubusercontent.com')].Arn" --output text)"
  if [[ -n "$existing" && "$existing" != "None" ]]; then
    log "the GitHub OIDC provider already exists in this account, Terraform will reuse it"
    tfvars="${REPO_ROOT}/terraform/terraform.tfvars"
    if ! grep -qs '^create_github_oidc_provider' "$tfvars"; then
      echo 'create_github_oidc_provider = false' >>"$tfvars"
    fi
  fi
fi
terraform -chdir="${REPO_ROOT}/terraform" apply -input=false -auto-approve -target=module.vpc -target=module.eks -target=module.ebs_csi_pod_identity

log "step 3/5: everything else (IAM, ECR, S3, secrets, logs, add-ons)"
terraform -chdir="${REPO_ROOT}/terraform" apply -input=false -auto-approve

log "step 4/5: kubeconfig and secret values"
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"
bash "${REPO_ROOT}/ops/seed-secrets.sh"

log "step 5/5: platform manifests"
kubectl -n "${PREFIX}-monitoring" rollout status "deployment/${PREFIX}-kps-operator" --timeout=10m
kubectl -n "${PREFIX}-external-secrets" rollout status "deployment/${PREFIX}-external-secrets-webhook" --timeout=10m
kubectl apply -k "${REPO_ROOT}/k8s/platform"

log "platform is up"
kubectl get nodes -o wide
terraform -chdir="${REPO_ROOT}/terraform" output
