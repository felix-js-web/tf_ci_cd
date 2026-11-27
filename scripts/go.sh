#!/usr/bin/env bash
# Usage: [GITHUB_OWNER=name] scripts/go.sh [repo-name] [--private|--public]
# One command, end to end:
#   checks tools + AWS + GitHub login -> bootstrap (terraform apply) -> creates the GitHub repo
#   -> wires environments/variables -> pushes -> first deploy starts.
# Prereqs: `aws sso login --profile felix` and `gh auth login` already done.
set -euo pipefail

REPO_NAME="${1:-tf_ci_cd}"
VISIBILITY="${2:---private}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export AWS_PROFILE="${AWS_PROFILE:-felix}"
export AWS_REGION="${AWS_REGION:-us-east-1}"

for tool in git terraform aws gh jq; do
  command -v "$tool" >/dev/null || { echo "MISSING: $tool (see guide.html, section 2)"; exit 1; }
done

echo "==> AWS identity (profile $AWS_PROFILE)"
aws sts get-caller-identity --query Account --output text >/dev/null \
  || { echo "Not logged in. Run: aws sso login --profile $AWS_PROFILE"; exit 1; }

# GITHUB_OWNER overrides the owner (e.g. an org); default is the logged-in user
gh auth status >/dev/null 2>&1 || { echo "Not logged in to GitHub. Run: gh auth login"; exit 1; }
OWNER="${GITHUB_OWNER:-$(gh api user --jq .login)}"
REPO="$OWNER/$REPO_NAME"
echo "==> GitHub repo will be: $REPO ($VISIBILITY)"

echo "==> Bootstrap (state bucket, OIDC, roles)"
terraform -chdir=bootstrap init -input=false
terraform -chdir=bootstrap apply -var "github_repo=$REPO"

echo "==> Git repo"
[ -d .git ] || git init -b main
git add -A
git commit -m "Initial commit: terraform + github actions + s3 site" || true

if gh repo view "$REPO" >/dev/null 2>&1; then
  # Repo already exists (created on github.com): connect to it
  git remote get-url origin >/dev/null 2>&1 \
    && git remote set-url origin "https://github.com/$REPO.git" \
    || git remote add origin "https://github.com/$REPO.git"
  # If it already has commits (e.g. an auto-created README), merge them in first
  git fetch origin
  if git rev-parse --verify origin/main >/dev/null 2>&1; then
    git merge origin/main --allow-unrelated-histories --no-edit
  fi
else
  gh repo create "$REPO" "$VISIBILITY" --source=. --remote=origin
fi

echo "==> GitHub environments + variables"
./scripts/setup-github.sh "$REPO"

git add -A
git commit -m "Set state bucket name" || true
git push -u origin main

echo "Done. Watch the deploy: gh run watch --repo $REPO"
