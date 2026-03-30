# Migration Plan: Terraform + Secrets + CloudFront

## Context
The fitness platform runs on a single EC2 in AWS account 624619197129
(same account as the MGC Xero project). It was set up manually with no
infrastructure-as-code. The repo lives under `romanrock/fitness-application`
on a GitHub account we can't easily access. The domain
`roman-fitness.duckdns.org` isn't accessible from the work network.

This plan migrates to match the pattern established for `musselburgh-golf-club-xero`:
Terraform-managed infra, Secrets Manager, GitHub Actions OIDC, CloudFront.

## Pre-requisites (already done)
- AWS account 624619197129 with CLI access (profile: `fitness-admin`)
- S3 bucket `mgc-terraform-state-624619197129` (reuse, new key path)
- DynamoDB table `mgc-terraform-lock` (reuse)
- GitHub OIDC provider (already exists)

---

## Phase 1: Move repo to jromanrock (~10 min)
- Create `jromanrock/fitness-application` (private)
- Push existing code from local clone
- Add deploy key for EC2 access
- Update EC2 git remote to point to new repo

## Phase 2: Terraform the existing EC2 (~1 hour)

### Option A: Import existing resources (preferred, no downtime)
Import the running EC2, security group, and IAM resources into Terraform
state so future changes are managed as code.

### Resources to manage:
- `aws_instance` (existing EC2 — import into state)
- `aws_eip` or current public IP assignment
- `aws_security_group` (existing — import)
- `aws_iam_role` + `aws_iam_instance_profile` (for Secrets Manager access)
- `aws_secretsmanager_secret` — fitness-platform/credentials
- `aws_ssm_parameter` — Strava tokens (app manages refresh)

### Terraform file structure:
```
infra/terraform/
├── backend.tf        # S3 backend (key: fitness-platform/terraform.tfstate)
├── main.tf           # EC2, SG, IAM, Secrets Manager, SSM
├── cloudfront.tf     # CloudFront distribution
├── variables.tf
├── outputs.tf
└── terraform.tfvars  # (gitignored) sensitive values
```

## Phase 3: Secrets Manager (~30 min)

### Secrets to store:
| Secret | Current location | Target |
|--------|-----------------|--------|
| FITNESS_JWT_SECRET | `.env` on EC2 | Secrets Manager |
| STRAVA_CLIENT_ID | `.env` on EC2 | Secrets Manager |
| STRAVA_CLIENT_SECRET | `.env` on EC2 | Secrets Manager |
| STRAVA_REFRESH_TOKEN | `.env` on EC2 | SSM Parameter (app updates it) |
| STRAVA_ACCESS_TOKEN | `.env` on EC2 | SSM Parameter (app updates it) |
| STRAVA_EXPIRES_AT | `.env` on EC2 | SSM Parameter (app updates it) |

### Code changes:
- Update `packages/config.py` to optionally read from Secrets Manager
  (same pattern as MGC: `FITNESS_USE_AWS_SECRETS=true` env var)
- Replace `scripts/pull_ssm_env.sh` with direct boto3 reads
- Strava token refresh must write back to SSM (like MGC's token storage)

## Phase 4: CloudFront (~30 min)

### Architecture:
```
User → CloudFront (HTTPS) → EC2:80 (HTTP)
                              ├── /api/*  → API container (port 8000)
                              └── /*      → Web container (port 80)
```

### Changes:
- CloudFront distribution with EC2 as custom origin (HTTP, port 80)
- Cache behaviors:
  - `/api/*` → no cache (forward all headers, cookies)
  - `/*` → cache static assets (TTL 300s)
- Remove Caddy service from docker-compose (CloudFront handles HTTPS)
- Replace Caddy with nginx for internal routing (api ↔ web)
- Or keep a simpler Caddy config without HTTPS (just reverse proxy on :80)

### Result:
- Stable URL: `https://<id>.cloudfront.net`
- Accessible from any network
- JWT auth handles access control (no password prompt needed)
- Static assets cached at edge

## Phase 5: GitHub Actions OIDC (~15 min)
- Create IAM role `github-actions-fitness` with trust for `jromanrock/fitness-application`
- Terraform workflow (plan on PR, apply on merge)
- Update `deploy.yml` to use OIDC + SSM for deploy (or keep SSH for docker-compose)

## Phase 6: DB backup automation (~15 min)
- Cron on EC2: daily `backup_db.sh` → S3
- Terraform creates the backup S3 bucket
- IAM role gets S3 write permission

---

## What changes for the running app
- Git remote changes from `romanrock` → `jromanrock`
- `.env` secrets replaced by Secrets Manager reads on boot
- Caddy replaced by CloudFront (HTTPS) + nginx/Caddy (HTTP-only routing)
- Domain changes from `roman-fitness.duckdns.org` → `<id>.cloudfront.net`
- Deploy flow stays the same: push to main → GitHub Actions → rebuild on EC2

## What doesn't change
- Docker Compose orchestration (api, worker, web)
- SQLite database (stays on EBS volume)
- Application code (FastAPI, React, worker)
- Strava sync, weather backfill, pipeline logic

## Estimated effort
| Phase | Time |
|-------|------|
| 1. Move repo | 10 min |
| 2. Terraform | 1 hour |
| 3. Secrets Manager | 30 min |
| 4. CloudFront | 30 min |
| 5. GitHub Actions OIDC | 15 min |
| 6. DB backup | 15 min |
| **Total** | **~2.5 hours** |

## Risks
- **Terraform import**: Importing existing EC2 requires matching the exact
  current config. If something mismatches, Terraform may want to recreate
  the instance (which would lose the SQLite DB). Mitigate by backing up
  the DB to S3 first.
- **CloudFront + API**: Need to ensure WebSocket/SSE aren't used (they're
  not, based on code review). POST/PUT requests work fine through CloudFront.
- **Strava OAuth redirect**: If Strava's OAuth callback URL is set to
  `roman-fitness.duckdns.org`, it needs updating to the CloudFront URL
  in the Strava developer portal.
