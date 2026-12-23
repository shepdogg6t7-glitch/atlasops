# CI/CD Roadmap Progress

This file mirrors the printed workbook.
Rule: one step = one branch = one pull request. Paste the merged PR link next to each item.

Update the dates and links as you go.

## M0 Baseline (Steps 2, 13)
Branch: `docs/baseline`

- [x] Tag current `main` as `v0.1.0`
- [x] Pin the SeaweedFS image in `compose.yaml` by digest ([#33](https://github.com/shepdogg6t7-glitch/atlasops/pull/33))
- [x] Fix documentation drift: updated active MinIO references in `README.md` to SeaweedFS and marked rate limiting complete in `CLAUDE.md`
- [x] List every workflow and required check that exists today:
  - `.github/workflows/backend-tests.yml` (`CI`): runs `test` (Python 3.10 `pytest` with Postgres 16 + `pgvector`, Node 24 frontend `lint`, `tsc --noEmit`, `build`), `Docker Build` (Buildx builds API/worker and web images, gates them with Trivy, uploads CycloneDX SBOMs, then publishes on `main` and `v*` tags), and `Security Scan` (Semgrep report-only, Trivy report-only filesystem scan, `pip-audit`, `npm audit --omit=dev --audit-level=high`, Gitleaks) on `pull_request` and pushes to `main` or `v*` tags.
  - `.github/workflows/infra.yml` (`Infrastructure`): runs OpenTofu formatting, initialization, validation, and plan on every pull request and push to `main`.
  - `.github/workflows/deploy-web.yml` (`deploy-web`): runs `web-checks` (Node 20 `npm ci`, `npm run lint`, `npm audit --audit-level=high`, Gitleaks) on `apps/web/**` and workflow changes (`push` to `main`, `pull_request`, `workflow_dispatch`).
  - Required status check: `test` (enforced by the active `Protections` repository ruleset on the default branch).
- [x] Record main-branch protections: the classic branch-protection endpoint is disabled (404), but the active `Protections` repository ruleset applies to the default branch. It requires a pull request and the `test` status check, requires review-thread resolution, and blocks branch deletion and non-fast-forward updates; required approving reviews: 0.
- [x] Count merged PRs since Oct 22 for the first DORA numbers: **14 merged PRs** (`#18`–`#23`, `#25`, `#27`–`#33`).
- [x] Add this file

## M1 Trustworthy build and tests (Steps 3, 4)
Branch: `ci/coverage-lint`

- [x] Coverage report in CI (`pytest --cov=apps/api --cov-report=term-missing`)
- [x] Lint and format check as its own job (`lint` job with `ruff`, `eslint`, and `tsc --noEmit`)
- [x] `scripts/smoke.sh`: register, login, project, upload, search; exits non-zero on failure
- [x] Pin `torch` (`torch==2.14.0` CPU wheel in Dockerfile and CI)
- [x] Plan the Python 3.10 upgrade (`docs/operations/python-upgrade-plan.md`)
- [x] Align Node version (`deploy-web.yml` updated to Node 24)
- [x] Check the `npm audit` step in `deploy-web.yml` (added `--omit=dev`)
- [x] Dependabot for pip, npm and github-actions (`.github/dependabot.yml`)

## M2 Sharper CI (Step 5)
Branch: `ci/cache-matrix`

- [x] Docker layer caching in the `docker-build` job (before: `154s` uncached; after: `31s` warm GHA cache (`306s` cold cache write))
- [x] Rename `deploy-web.yml` to `web-checks.yml` (checks-only workflow; Vercel handles deployments)
- [x] Matrix build across two language versions (Python `3.10` and `3.12` with `test` aggregator gate)
- [x] Artifact upload (`coverage.xml` uploaded as `coverage-report`)
- [x] Main-branch protection reviewed: the active `Protections` repository ruleset requires PRs and `test`, resolves review threads, and blocks deletion/force-push; zero approvals are required.

## M3 Better images (Step 6)
Branch: `docker/multistage-ghcr`

- [x] Multi-stage Dockerfiles (web: 1.89GB -> 385MB; API/worker: 2.49GB -> 2.24GB)
- [x] Non-root containers (API/worker use UID 10001; web uses the `node` user)
- [x] Push versioned images to GitHub Container Registry from CI (SHA, semver, and `latest` tags; publishing runs on `main` and `v*` tags)

## M4 Security gate (Step 12)
Branch: `sec/trivy-semgrep-sbom`

- [x] Trivy scans the built API/worker and web images
- [x] Trivy fails the build on fixed HIGH and CRITICAL image findings (`ignore-unfixed: true`)
- [x] Semgrep static analysis (`p/default`, report-only)
- [x] CycloneDX SBOMs for both images are saved as the `image-sboms` artifact
- [x] Document which findings fail the build and which only warn

Gate behavior: image Trivy findings at HIGH or CRITICAL severity with a known fix block publication; unfixed image findings are excluded. Semgrep and the filesystem Trivy scan report findings without failing the build. Semgrep currently reports a heuristic Flask/XSS finding on the rate-limit key builder, which returns a Redis key rather than an HTTP response. `pip-audit`, production `npm audit` HIGH findings, and Gitleaks remain blocking, subject to the explicit dependency ignores in the workflow.

## M5 Infrastructure as code (Step 7)
Branch: `infra/opentofu`

- [x] Decide target: local kind cluster
- [x] `infra/` folder with OpenTofu
- [x] `tofu fmt`, `validate` and `plan` run on every PR

## M6 Kubernetes (Step 8)
Branch: `k8s/base`

- [x] Deployments for api, worker and web; Services for api and web (the worker consumes Kafka and has no inbound listener)
- [x] Config in a ConfigMap, credentials in a Secret
- [x] Ingress with TLS
- [x] Existing Compose data services exposed through Kubernetes Services/EndpointSlices; in-cluster migration deferred
- [x] Kustomize base and local overlay

## M7 GitOps and canary (Steps 9, 10)
Branch: `deploy/argocd-rollouts-manifests`

- [x] Argo CD (or Flux) syncs `deploy/` from Git
- [x] Image tag changed through a PR, sync observed
- [x] Argo Rollouts canary on the API (10, 50, 100 percent)
- [x] Rollback demonstrated
- [x] Staging and production environments with an approval gate (production defined with manual sync; sync demonstrated via `argocd app sync`; Rollout created and promoted; rollback demonstrated via `kubectl argo rollouts undo`; all data services provisioned — postgres pgvector, redis, seaweedfs helm, redpanda; all pods healthy 1/1 — see `docs/m7-production-gate.md`)

Production approval-gate spec: `docs/m7-production-gate.md` (manual-sync-only Argo CD Application, PR approval flow, SyncWindow/annotation option, rollback via Argo CD history, evidence table).

Verified on `kind-atlasops-local` through PR #58: staging synced from the PR
branch, promoted the API image through 10%, 50%, and 100%, then rolled back to
the previous published image through the same canary steps.

Production deployment verified on `kind-atlasops-prod-local` through PRs #64–#70:
production image tag changed via PR, manual sync gate enforced via Argo CD
(syncPolicy without `automated`), Rollout canary promoted 10/50/100, rollback
demonstrated via `kubectl argo rollouts undo`. All data services provisioned
(postgres pgvector, redis, seaweedfs helm, redpanda), `atlasops-runtime`
Secret populated, TLS configured with self-signed certificate, all pods healthy
1/1. Endpoint verified: `curl -sk https://atlasops-production.local/health`
→ `{"status":"ok"}`.

## M8 Observability (Step 11)
Branch: `obs/prometheus-grafana`

- [x] `/metrics` endpoint on the API
- [x] Prometheus scraping config (`docs/prometheus.yml`)
- [x] Grafana dashboard docs: request rate, errors, latency (`docs/grafana-dashboard.md`)
- [x] One SLO and one alert tied to it (`docs/grafana-dashboard.md`)

## M9 Show your work (Steps 13, 14)
Branch: `docs/delivery-pipeline`

- [x] `docs/dora.md` with the five DORA numbers
- [x] Architecture diagram in the README
- [x] Evidence table in the README (step, PR link, screenshot)
- [x] Bring over the README polish from `atlasops-fullstack`: live demo link, screenshots, architecture diagram, cost section

## Definition of done

- [x] A pull request triggers tests, scans and an image build with no manual steps
- [x] A merge produces a versioned image in the registry
- [x] The cluster is created from code and the app is deployed from Git
- [x] A canary rollout and a rollback have both been demonstrated
- [x] A dashboard shows request rate, errors and latency, with one alert tied to an SLO
- [x] README shows the diagram, the evidence table and the DORA numbers
