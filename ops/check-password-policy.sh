#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: check-password-policy.sh <base-url>

Calls POST /api/admin/check-password with weak and strong examples from the
personal variant (minimum length 16, symbol not required).
Fails if a weak password is accepted or a strong password is rejected.

Exit codes: 0 policy is correct, 1 wrong usage or service not reachable, 2 policy is wrong
USAGE
}

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && {
  usage
  exit 0
}
[[ $# -eq 1 ]] || {
  usage >&2
  exit 1
}

base_url="${1%/}"
command -v curl >/dev/null 2>&1 || {
  echo "curl is not installed" >&2
  exit 1
}

weak=(
  "Art2026"
  "Exhibition2026!"
  "Abcdefghijklm12"
  "exhibitionsforall2026"
  "ALLCAPSEXHIBITION2026"
  "NoDigitsInThisLongPassword"
  "password"
)
strong=(
  "Abcdefghijklmn12"
  "GalleryOpening2026Spring"
  "MonetWaterLilies1906Paris"
)

accepted() {
  local response
  response="$(curl -fsS --max-time 5 -X POST "${base_url}/api/admin/check-password" \
    -H 'content-type: application/json' -d "{\"password\": \"$1\"}")" || {
    echo "cannot reach ${base_url}" >&2
    exit 1
  }
  grep -Eq '"ok": *true' <<<"$response"
}

errors=0
for password in "${weak[@]}"; do
  if accepted "$password"; then
    echo "FAIL weak password was accepted: ${password}"
    errors=$((errors + 1))
  else
    echo "OK   weak password rejected (${#password} chars)"
  fi
done
for password in "${strong[@]}"; do
  if accepted "$password"; then
    echo "OK   strong password accepted (${#password} chars, no symbol needed)"
  else
    echo "FAIL strong password was rejected: ${password}"
    errors=$((errors + 1))
  fi
done

if [[ "$errors" -gt 0 ]]; then
  echo "password policy check failed with ${errors} error(s)"
  exit 2
fi
echo "password policy matches the variant: min length 16, symbol not required"
