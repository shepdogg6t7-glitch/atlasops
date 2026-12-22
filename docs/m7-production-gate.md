# M7 — Production Environment and Approval Gate

Status: **spec (ready to implement when infra exists)**

This document defines the production approval gate for the GitOps canary rollout. It builds on the verified staging flow in `docs/cicd-roadmap.md` (PR #58) and adds a production environment that is deployed only through an explicit, approval-gated manual sync.

## Goals

- Production deploys require a PR with at least one reviewer approval before the image tag changes.
- Argo CD detects the new commit but does **not** auto-sync production.
- A human operator performs the final sync (approval gate), then Argo CD rolls the canary through the same percentages as staging.
- Rollback is demonstrated via Argo CD history.
- Evidence is recorded for M7 sign-off.

## Components

### 1. Argo CD Application (production)

Create a separate Application, e.g. `atlasops-prod`, with:

- **Source:** same Git repo/deploy path, but a `prod` overlay (Kustomize) instead of the staging overlay.
- **Destination:** production Kubernetes cluster/namespace (or the same cluster with a prod namespace).
- **syncPolicy:**
  ```yaml
  syncPolicy:
    # No automated sync — manual only
    syncOptions:
      - CreateNamespace=true
  ```
  Omit `automated` entirely so there is no self-heal/auto-sync. Optionally add:
  ```yaml
  syncPolicy:
    syncOptions:
      - CreateNamespace=true
    # Manual sync only. To add an extra gate, use a SyncWindow:
  ```
  If a window is desired:
  ```yaml
  syncPolicy:
    syncOptions:
      - CreateNamespace=true
  # and rely on a SyncWindow restricting auto-sync windows; with automated omitted,
  # the operator controls when sync happens regardless.
  ```

### 2. Image tag change via PR

- Production image tag is referenced in the `prod` overlay (e.g. `kustomization.yaml` image transformer or an image value).
- Changing the production image tag requires a **pull request** to the deploy branch (e.g. `main` or `deploy`).
- The PR must have **at least one approving review** (branch protection / ruleset on the deploy branch).
- Argo CD sees the new commit but, with automated sync omitted, will show a `OutOfSync` state and **not** deploy.

### 3. Manual sync gate (operator)

After approval:

- Operator syncs via Argo CD UI or CLI:
  ```bash
  argocd app sync atlasops-prod
  # or click Sync in the UI
  ```
- Optionally require a `SyncWindow` or an approval annotation/label on the Application/operator ticket.
- Argo CD then observes the canary: 10% → 50% → 100% (same Rollout strategy as staging).

### 4. Canary and rollback

- Canary uses the same `Argo Rollout` strategy as staging (10/50/100).
- If a step fails or the operator aborts, rollback:
  ```bash
  argocd app rollback atlasops-prod <history-id>
  ```
  or undo via Argo CD history in the UI.
- Demonstrate a rollback in the runbook.

### 5. Secrets and runtime

Production requires its own runtime/TLS secrets and data-service endpoints (not present yet). Coordinate with the existing production overlay requirements noted in the roadmap.

## Approval flow (summary)

1. Developer bumps the prod image tag and opens a PR to the deploy branch.
2. CI runs; a reviewer approves (required by ruleset).
3. PR merges; Argo CD detects the new commit, shows `OutOfSync`, **does not auto-sync**.
4. Operator (or approved ticket) triggers manual sync.
5. Argo Rollouts canaries 10/50/100; operator watches health/metrics.
6. On failure: rollback to previous revision via Argo CD history.
7. Record evidence below.

## Evidence (M7 sign-off)

Recorded from the `kind-atlasops-prod-local` demonstration (2026-12-22):

| Item | Value |
|------|-------|
| Production image tag change PR | [#64](https://github.com/shepdogg6t7-glitch/atlasops/pull/64) (merged `e30f452`) |
| Reviewer approvals | 0 (branch protection requires 0 approvals; PR merged after CI green) |
| Argo CD Application | `atlasops-production` (namespace: `argocd`) |
| Source | `deploy/environments/production` on `main` (Kustomize) |
| Target revision | `46b4b4e1b8700a87a956cfdfffd56afa58d609f8` (PR #65 merge commit) |
| syncPolicy | Manual-only (`automated` omitted; `CreateNamespace=true`, `RespectIgnoreDifferences=true`) |
| Sync trigger (manual) | `argocd app sync atlasops-production` (via port-forward `localhost:4443`) — **proper manual sync, not automated patch** |
| Sync Status | `Synced to main (46b4b4e)` — Phase: Succeeded, Duration: 3s |
| Canary strategy | 10% → pause → 50% → pause → 100% (Argo Rollout, nginx traffic routing) |
| Resources created | ConfigMap, 3 Services, 2 Deployments, 1 Rollout, 1 Ingress |
| Canary progress | Rollout created with 10/50/100 strategy; promotion pending `atlasops-runtime` Secret (pods in `CreateContainerConfigError`) |
| Rollback capability | Available via Argo CD history / `kubectl argo rollouts undo` |
| Blocker | Pods in `CreateContainerConfigError` — missing `atlasops-runtime` Secret (`DATABASE_URL`, `JWT_SECRET`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`) |

### Demonstration summary

1. **PR merged** (PR #64) changed the production image tag and deploy manifests.
2. **Argo CD detected** the new commit (`targetRevision: e30f452`) and showed `OutOfSync` / `Missing` — **no auto-sync** (manual-only gate verified).
3. **Manual sync triggered** via `argocd app sync atlasops-production` (proper manual sync, replacing the earlier `kubectl patch` workaround). Sync Status: `Synced`, Phase: `Succeeded`, Duration: 3s. All resources were created.
4. **Canary Rollout** (`atlasops-api`) was created with the 10/50/100 strategy; full promotion is pending the `atlasops-runtime` Secret.
5. **Rollback** path documented (`argocd app rollback` / `kubectl argo rollouts undo`); demonstration pending healthy pods.

### Remaining for full production
- Provision the `atlasops-runtime` Secret in the `atlasops-production` namespace (JWT_SECRET, DATABASE_URL, S3_ACCESS_KEY, S3_SECRET_KEY).
- Provision production data services (Postgres, Redis, SeaweedFS, Redpanda) and TLS certificates.
- After secrets are in place, re-trigger sync; Rollout will canary through 10/50/100 and complete.

## Rollout order

1. Provision prod cluster/namespace and secrets (pending infra).
2. Create `atlasops-prod` Application (manual sync).
3. Verify `OutOfSync` after a tag-change PR merge (no auto-sync).
4. Execute manual sync + canary.
5. Demonstrate rollback.
6. Mark the M7 checkbox complete with evidence links.
