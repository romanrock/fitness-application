# Security

## Secrets Management

| Secret | Where stored | How to rotate |
|--------|-------------|---------------|
| JWT signing secret | AWS Secrets Manager `fitness-platform/credentials` | Update in AWS console, restart containers |
| Strava OAuth credentials | AWS Secrets Manager `fitness-platform/credentials` | Update in AWS console |
| Strava OAuth tokens | AWS SSM Parameter Store `/fitness-platform/strava-tokens` | App auto-refreshes; manual: update in AWS console |

**Never commit secrets to git.** All secrets are injected via environment variables at runtime.

## CI Pipeline

Every push triggers:
- **Linting:** ruff check + format
- **Tests:** pytest
- **Security scan:** Trivy (dependency vulnerabilities, secret detection, Terraform misconfigs)
- **Deploy:** SSM Run Command to EC2 (main branch only)
- **Health check:** CloudFront endpoint verification post-deploy

## Pre-commit Hooks

Installed via `.pre-commit-config.yaml`:
- **gitleaks:** Blocks commits containing secrets
- **ruff:** Python linting and formatting

## Dependency Management

- **Dependabot** enabled for GitHub Actions, pip, npm, and Docker
- GitHub Actions pinned to commit SHAs
- Dependabot auto-creates PRs for vulnerable/outdated dependencies

## Docker Security

- API and worker containers run as non-root user (UID 1000)
- `.dockerignore` excludes `.env`, `.git`, Terraform state
- Slim base images (python:3.12-slim)

## AWS Security

- OIDC authentication from GitHub Actions
- EC2 instance uses IAM instance profile (no static credentials)
- CloudFront enforces HTTPS
- S3 backup bucket has 90-day lifecycle expiry

## Reporting Vulnerabilities

Contact the repository owner directly.
