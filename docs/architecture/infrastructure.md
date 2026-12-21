# AtlasOps Infrastructure

## Overview

AtlasOps is a Next.js 16 application deployed to Cloudflare Workers via OpenNext (`@opennextjs/cloudflare`). The stack includes:

- **Web** — Next.js app (OpenNext), deployed to Cloudflare Workers
- **API** — FastAPI backend (Python 3.10), PostgreSQL + pgvector
- **Worker** — document ingestion consumer (Kafka/Redpanda → S3 → pgvector)
- **Object Storage** — SeaweedFS (S3-compatible), replaced MinIO
- **Message Bus** — Redpanda (Kafka-compatible)
- **Cache** — Redis

## Repository Structure

```
apps/
  web/          Next.js frontend (OpenNext → Cloudflare Workers)
  api/          FastAPI backend + document worker
infra/          Infrastructure definitions
packages/       Shared packages
```

## Wrangler Configuration

File: `apps/web/wrangler.jsonc`

```jsonc
{
  "name": "atlasops",
  "main": ".open-next/worker.js",
  "compatibility_date": "2026-10-25",
  "compatibility_flags": ["nodejs_compat"],
  "upload_source_maps": false,
  "previews": {},
  "assets": {
    "directory": ".open-next/assets",
    "binding": "ASSETS",
  },
}
```

- `"previews": {}` — required for `wrangler preview` (open beta); empty because there are no bindings/secrets to isolate
- `"assets"` — OpenNext static asset directory bound as `ASSETS`

## Workers Builds

`atlasops` deploys via [Cloudflare Workers Builds](https://developers.cloudflare.com/workers/ci-cd/builds/), connected to `shepdogg6t7-glitch/atlasops` (production branch: `main`).

### Production (push to `main`)

| Setting        | Value                                      |
| -------------- | ------------------------------------------ |
| Root directory | `apps/web`                                 |
| Build command  | `npx opennextjs-cloudflare build`          |
| Deploy command | `npx wrangler deploy`                      |
| Build caching  | **Off** (fresh `npm ci` every build)       |
| Auto-build     | Enabled                                    |
| URL            | `https://atlasops.shepdogg6t7.workers.dev` |

### Preview (push to any non-`main` branch)

| Setting         | Value                                               |
| --------------- | --------------------------------------------------- |
| Root directory  | `apps/web`                                          |
| Build command   | `npx opennextjs-cloudflare build`                   |
| Preview command | `npx wrangler preview`                              |
| Build caching   | **Off**                                             |
| Watch paths     | include `*`, exclude `node_modules/**, .git/`       |
| URL pattern     | `https://<branch>-atlasops.shepdogg6t7.workers.dev` |

### How the build runs

1. Workers Builds auto-installs dependencies (`npm clean-install`) — fresh, since caching is off.
2. **Build command** runs `npx opennextjs-cloudflare build` → produces `.open-next/worker.js`.
3. **Deploy/Preview command** runs `npx wrangler deploy` (prod) or `npx wrangler preview` (preview) → uploads assets + deploys the Worker.

### Gotchas

- **`wrangler.jsonc` must include `"previews": {}`** for `wrangler preview` to create a Preview deployment.
- **Root directory is `apps/web`**, not `/` — the Next.js app and `wrangler.jsonc` live there (monorepo).
- **The OpenNext build must run before deploy.** It lives in the _build command_; the deploy command only runs `wrangler deploy`/`wrangler preview`. Don't leave the build command empty or the deploy will have no `.open-next` output.
- **`npm ci` is not in the build command** — Workers Builds auto-installs deps before the build command. Adding `npm ci` there causes a redundant double install (~25s wasted).
- **Build caching is off by design** — guarantees a clean `node_modules` every build. Turn it back on only if build speed matters more than reproducibility.
- **`last_deployed_from` shows `wrangler`** even for Workers Builds deploys, because the deploy command invokes `wrangler`. This is expected — it does **not** mean the deploy was manual.
- **Preview builds can take 1–2 minutes to register** after a push. Don't assume the build didn't trigger just because it's not visible immediately.
- **The build token** (`faa00044…`) authenticates deploys _from_ Workers Builds — it is not a Cloudflare API token and can't be used for API calls.

### CI vs. Workers Builds

GitHub Actions CI (`Docker Build`, `Security Scan`, `test`) is separate from Workers Builds. Workers Builds posts its own check (`Workers Builds: atlasops`) to PRs based on the preview build. If that check is a required status check, a passing preview build is needed before merge.

## SeaweedFS Migration (issue #11)

Replaced MinIO (archived upstream, community fork `pgsty/minio`) with SeaweedFS.

### compose.yaml changes

| Setting       | MinIO (before)                           | SeaweedFS (after)                           |
| ------------- | ---------------------------------------- | ------------------------------------------- |
| Service name  | `minio`                                  | `seaweedfs`                                 |
| Image         | `pgsty/minio@sha256:...`                 | `chrislusf/seaweedfs:latest`                |
| Command       | `server /data --console-address ":9001"` | `weed mini -dir=/data`                      |
| S3 port       | 9000                                     | 8333                                        |
| Console port  | 9001                                     | (none)                                      |
| Cred env vars | `MINIO_ROOT_USER/PASSWORD`               | `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` |
| Volume        | `minio-data`                             | `seaweedfs-data`                            |
| Healthcheck   | none                                     | `wget --spider http://localhost:8333/`      |

### Environment (`.env.example`)

```
S3_ENDPOINT=http://localhost:8333
S3_REGION=us-east-1
S3_BUCKET=atlasops-documents
S3_ACCESS_KEY=minioadmin
S3_SECRET_KEY=change-me-local-only
```

### Bucket creation

The app creates the bucket on startup via `apps/api/storage.py:ensure_bucket()` — calls `list_buckets()` then `s3_client.create_bucket()` if missing. SeaweedFS `S3_BUCKET` auto-creation is a bonus, not required.

### Smoke test

`apps/api/tests/test_s3_smoke.py` — verifies bucket creation, file upload, and download roundtrip using `unittest.mock.MagicMock` (moto was removed because its botocore interception breaks when `sentence-transformers` is imported first in CI).

## Local Development

```bash
cp .env.example .env
# Edit .env — set JWT_SECRET (32+ chars), POSTGRES_PASSWORD, S3_SECRET_KEY
docker compose up -d --build
```

Services start on:

- PostgreSQL: 5432
- Redis: 6379
- SeaweedFS S3: 8333
- Redpanda: 19092 (external), 9092 (internal)
- API: 8000 (internal), 8001 (localhost)
- Web: 3000

## Migrating from MinIO

1. Copy objects from the old `minio-data` volume into `seaweedfs-data` before switching, **or**
2. Re-upload documents after the app recreates the bucket via `ensure_bucket()` on startup.

## CI

GitHub Actions workflow (`.github/workflows/backend-tests.yml`):

- Runs on PRs and pushes to `main`
- Backend tests (Python + PostgreSQL + pgvector)
- Frontend lint, type-check, build (Node 24)
- Docker build (api, worker, web)
- Security scans (Trivy, pip-audit, npm audit, gitleaks)

Cloudflare Workers Builds runs separately on the dashboard — production builds on pushes to `main`, preview builds on PR branches. See the Workers Builds section above for configuration details and gotchas.

### Previous config (superseded)

The original config used `npm ci` as the build command and `npm run deploy` (which ran `opennextjs-cloudflare build && opennextjs-cloudflare deploy`) as the deploy command, with caching on. It worked but double-installed dependencies (~25s wasted per build). The current config is cleaner: Workers Builds auto-installs deps, the build command only runs `opennextjs-cloudflare build`, and the deploy command only runs `wrangler deploy`/`wrangler preview`.

### Early failed builds

The first two Workers Builds attempts failed — root directory was `/` (not `apps/web`) and the build command was empty (only `npx wrangler deploy`), so there was no `.open-next/worker.js` to deploy. Fixed by setting root directory to `apps/web` and build command to `npx opennextjs-cloudflare build`. Don't revert these.

## SeaweedFS / S3 and the Worker Environment

The Worker (OpenNext bundle) reads S3 configuration at build/runtime via environment variables. These are set in Workers Builds settings (production and preview sections) and also in `.env` for local development:

| Variable        | Purpose                    | Local (`.env.example`)  | Workers Builds            |
| --------------- | -------------------------- | ----------------------- | ------------------------- |
| `S3_ENDPOINT`   | S3-compatible API endpoint | `http://localhost:8333` | Set in dashboard env vars |
| `S3_REGION`     | S3 region                  | `us-east-1`             | Set in dashboard env vars |
| `S3_BUCKET`     | Bucket for document files  | `atlasops-documents`    | Set in dashboard env vars |
| `S3_ACCESS_KEY` | S3 access key              | `minioadmin`            | Set in dashboard env vars |
| `S3_SECRET_KEY` | S3 secret key              | `change-me-local-only`  | Set in dashboard env vars |

The API service (`apps/api/storage.py`) calls `ensure_bucket()` on startup — it lists buckets and creates `S3_BUCKET` if missing. This means SeaweedFS's `S3_BUCKET` auto-creation (set in the `seaweedfs` compose service env) is a bonus, not required.

When deploying via Workers Builds, ensure `S3_ENDPOINT` points to the SeaweedFS service (`http://seaweedfs:8333` inside Compose, or the deployed SeaweedFS endpoint in production), not the old MinIO port `9000`.
