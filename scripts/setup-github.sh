#!/usr/bin/env bash
# Usage: scripts/setup-github.sh <owner/repo>
# Run AFTER `terraform apply` in bootstrap/. Needs: gh (logged in), terraform, jq.
#   1. writes the state bucket name into infra/envs/*.backend.hcl
#   2. creates the GitHub Environments dev/test/prod
#   3. sets AWS_ROLE_ARN in each environment + AWS_ROLE_ARN_DEV as a repo variable
set -euo pipefail

REPO="${1:?usage: $0 <owner/repo>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Reading bootstrap outputs"
STATE_BUCKET="$(terraform -chdir="$ROOT/bootstrap" output -raw state_bucket)"
ROLES_JSON="$(terraform -chdir="$ROOT/bootstrap" output -json deploy_role_arns)"

echo "==> Patching backend files with bucket: $STATE_BUCKET"
for env in dev test prod; do
  # BSD sed (macOS) needs the empty string after -i
  sed -i '' "s|<STATE_BUCKET>|$STATE_BUCKET|; s|^bucket .*|bucket       = \"$STATE_BUCKET\"|" \
    "$ROOT/infra/envs/$env.backend.hcl"
done

for env in dev test prod; do
  ROLE_ARN="$(echo "$ROLES_JSON" | jq -r ".${env}")"
  echo "==> Environment $env -> $ROLE_ARN"
  gh api -X PUT "repos/$REPO/environments/$env" --silent
  gh variable set AWS_ROLE_ARN --env "$env" --repo "$REPO" --body "$ROLE_ARN"
done

gh variable set AWS_ROLE_ARN_DEV --repo "$REPO" --body "$(echo "$ROLES_JSON" | jq -r .dev)"

echo "Done. Commit the patched backend files, then push to main."
echo "Approval gates: GitHub -> Settings -> Environments -> prod -> Required reviewers."
