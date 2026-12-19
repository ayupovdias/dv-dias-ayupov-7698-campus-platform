#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: deploy.sh <prod|staging> <image-tag> [git-sha]

Deploys the overlay k8s/overlays/<env> with the app and ops images from Amazon ECR.
The tag (git SHA or semver like v1.2.0) is resolved to an image digest first,
so the cluster always runs exactly the image that was scanned and pushed.
The tag "latest" is refused.

Exit codes: 0 deployed and ready, 1 wrong usage or missing tool, 2 image not found, 3 rollout failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -ge 2 && $# -le 3 ]] || {
  usage >&2
  exit 1
}

env="$1"
tag="$2"
git_sha="${3:-$tag}"
ns="$(namespace_for "$env")"
[[ "$tag" != "latest" ]] || die 1 "deploying the latest tag is not allowed"

need aws kubectl

registry="${ECR_REGISTRY:-$(ecr_registry)}"

digest_of() {
  local repository="$1"
  aws ecr describe-images --region "$AWS_REGION" --repository-name "$repository" \
    --image-ids "imageTag=${tag}" --query 'imageDetails[0].imageDigest' --output text 2>/dev/null || true
}

app_digest="$(digest_of "${PREFIX}-campus-app")"
ops_digest="$(digest_of "${PREFIX}-ops")"
[[ "$app_digest" == sha256:* ]] || die 2 "image ${PREFIX}-campus-app:${tag} is not in ECR"
[[ "$ops_digest" == sha256:* ]] || die 2 "image ${PREFIX}-ops:${tag} is not in ECR"

workdir="${REPO_ROOT}/k8s/.deploy/${env}"
mkdir -p "$workdir"
cat >"${workdir}/kustomization.yaml" <<EOF
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../overlays/${env}
images:
  - name: campus-app
    newName: ${registry}/${PREFIX}-campus-app
    digest: ${app_digest}
  - name: campus-ops
    newName: ${registry}/${PREFIX}-ops
    digest: ${ops_digest}
patches:
  - target:
      kind: Deployment
      name: ${PREFIX}-app
    patch: |-
      - op: add
        path: /spec/template/spec/containers/0/env
        value:
          - name: APP_VERSION
            value: "${tag}"
          - name: GIT_SHA
            value: "${git_sha}"
EOF

log "deploying ${tag} (${app_digest}) to ${ns}"
kubectl apply -k "$workdir"

kubectl -n "$ns" rollout status "statefulset/${PREFIX}-postgres" --timeout=10m || die 3 "postgres is not ready"
kubectl -n "$ns" rollout status "deployment/${PREFIX}-postgres-exporter" --timeout=5m || die 3 "postgres-exporter is not ready"
kubectl -n "$ns" rollout status "deployment/${PREFIX}-app" --timeout=10m || die 3 "app rollout failed"

log "deployed ${tag} to ${ns}"
kubectl -n "$ns" get deployment,statefulset,hpa,pods -o wide
