# Python 3.10 Upgrade Plan

## Current State
- Runtime image (`apps/api/Dockerfile`): `python:3.10-slim`
- CI workflow (`.github/workflows/backend-tests.yml`): `python-version: "3.10"`
- Python 3.10 reaches upstream end-of-life in October 2026.

## Target Version
- Upgrade to **Python 3.12** (`python:3.12-slim` in `apps/api/Dockerfile` and `python-version: "3.12"` in CI), supported through October 2028 with prebuilt wheels for `torch==2.14.0`, `psycopg2-binary`, `argon2-cffi`, and `pydantic`.

## Rollout Steps
1. **CI Matrix Validation (M2):** Add `"3.12"` alongside `"3.10"` in `.github/workflows/backend-tests.yml` to verify unit tests, `pip-audit`, and `ruff` checks on Python 3.12.
2. **Container Image Cutover (M3):** Update `FROM python:3.10-slim` to `FROM python:3.12-slim` in `apps/api/Dockerfile`, rebuild `api` and `worker` images, and verify `all-MiniLM-L6-v2` pre-download and `scripts/smoke.sh`.
3. **CI Cleanup:** Remove `"3.10"` from the CI matrix once `python:3.12-slim` is merged to `main`.
