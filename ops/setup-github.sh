#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'USAGE'
Usage: setup-github.sh [owner/repo]

Configures the GitHub repository with the GitHub CLI (gh auth login first):
  repository variables  AWS_ROLE_ARN, AWS_REGION, EKS_CLUSTER (no secrets, no keys)
  environments          staging (no approval), prod (approval by the repo owner)
  branch protection     main: pull request, passing checks, no force push

Default repository: ayupovdias/dv-dias-ayupov-7698-campus-platform
Exit codes: 0 configured, 1 missing tool, 2 a GitHub API call failed
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}

repo="${1:-ayupovdias/${PREFIX}-campus-platform}"
owner="${repo%%/*}"
need gh

log "repository variables"
role_arn="$(terraform -chdir="${REPO_ROOT}/terraform" output -raw github_actions_role_arn 2>/dev/null || true)"
if [[ "$role_arn" == arn:aws:iam::* ]]; then
  gh variable set AWS_ROLE_ARN --repo "$repo" --body "$role_arn"
else
  log "skip AWS_ROLE_ARN: run this script again after terraform apply"
fi
gh variable set AWS_REGION --repo "$repo" --body "$AWS_REGION"
gh variable set EKS_CLUSTER --repo "$repo" --body "$CLUSTER_NAME"

log "environments"
owner_id="$(gh api "users/${owner}" --jq .id)" || die 2 "cannot read user ${owner}"
gh api -X PUT "repos/${repo}/environments/staging" --silent || die 2 "cannot create staging"
gh api -X PUT "repos/${repo}/environments/prod" --silent --input - <<EOF || die 2 "cannot create prod"
{
  "wait_timer": 0,
  "reviewers": [{"type": "User", "id": ${owner_id}}],
  "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}
}
EOF
for policy in "main:branch" "v*:tag"; do
  gh api -X POST "repos/${repo}/environments/prod/deployment-branch-policies" \
    -f "name=${policy%%:*}" -f "type=${policy##*:}" --silent 2>/dev/null || true
done

log "branch protection for main"
gh api -X PUT "repos/${repo}/branches/main/protection" --silent --input - <<'EOF' || die 2 "cannot protect main"
{
  "required_status_checks": {
    "strict": true,
    "contexts": ["lint-test", "gitleaks", "pip-audit", "iac-scan", "image-scan", "password-policy"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "required_approving_review_count": 0,
    "dismiss_stale_reviews": true
  },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
EOF

log "done: ${repo} is configured"
