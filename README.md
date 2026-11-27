# Terraform + GitHub Actions: S3 static site in dev / test / prod

```
bootstrap/   one-time: state bucket, GitHub OIDC provider, one deploy role per env
infra/       the real stack: private S3 bucket + CloudFront (OAC), selected by -var-file
  envs/      dev|test|prod .tfvars and .backend.hcl (separate state file per env)
site/        plain HTML that gets synced to the env's bucket
.github/workflows/
  ci.yml          PR: fmt + validate + plan (dev)
  deploy.yml      push to main: dev -> test -> prod
  deploy-env.yml  reusable: terraform apply, s3 sync, CloudFront invalidation
```

Each env gets its own bucket `static-site-<env>-<account_id>`, its own state file `<env>/terraform.tfstate`
and its own IAM role that can only touch that env.

## Security model
- Buckets fully private (public access block), encrypted, versioned, TLS-only policy.
- Only the env's CloudFront distribution can read objects (Origin Access Control).
- No AWS keys in GitHub: Actions assumes a role via OIDC, role is pinned to this repo + GitHub Environment.
- Role per env: the dev role cannot read or write prod state or prod buckets.

## Setup (once)
1. Bootstrap (needs AWS admin creds locally):
   ```
   cd bootstrap
   terraform init
   terraform apply -var github_repo=<owner>/<repo>
   ```
   Note the outputs `state_bucket` and `deploy_role_arns`.
2. Put the state bucket name into the three `infra/envs/*.backend.hcl` files (`<STATE_BUCKET>`).
3. Push the repo to GitHub. Settings -> Environments -> create `dev`, `test`, `prod`.
   In each, add variable `AWS_ROLE_ARN` = that env's role ARN. On `prod` (and `test`) add Required reviewers.
4. Settings -> Secrets and variables -> Actions -> Variables: `AWS_ROLE_ARN_DEV` = dev role ARN (used by PR plans).
5. Push to `main`. Watch dev deploy, approve test and prod.

## Local try-out
```
cd infra
terraform init -backend-config=envs/dev.backend.hcl
terraform plan -var-file=envs/dev.tfvars
```
Switching env locally: `terraform init -reconfigure -backend-config=envs/test.backend.hcl`.

## Day to day
Edit `site/index.html`, commit, push. The pipeline syncs it and invalidates the cache.
