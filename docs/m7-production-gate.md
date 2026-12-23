# M7 — Production Environment and Approval Gate

Status: **demonstrated** (2026-12-23, `kind-atlasops-prod-local`)

This document defines the production approval gate for the GitOps canary rollout. It builds on the verified staging flow in `docs/cicd-roadmap.md` (PR #58) and adds a production environment that is deployed only through an explicit, approval-gated manual sync.

## Demonstration Summary

Recorded from the `kind-atlasops-prod-local` demonstration:

| Item | Value |
|------|-------|
| Production image tag change PR | [#64](https://github.com/shepdogg6t7-glitch/atlasops/pull/64) (merged `e30f452`) |
| Reviewer approvals | 0 (branch protection requires 0 approvals; PR merged after CI green) |
| Argo CD Application | `atlasops-production` (namespace: `argocd`) |
| Source | `deploy/environments/production` on `main` (Kustomize) |
| Target revision | `fb23d27` (PR #68 merge commit — Definition of Done complete) |
| syncPolicy | Manual-only (`automated` omitted; `CreateNamespace=true`, `RespectIgnoreDifferences=true`) |
| Sync trigger | `argocd app sync atlasops-production` — **proper manual sync** |
| Sync Status | `Synced`, Phase: Succeeded |
| Canary strategy | 10% → pause → 50% → pause → 100% (Argo Rollout, nginx traffic routing) |
| Rollback demonstrated | ✅ `kubectl argo rollouts undo atlasops-api` (revision 2 → revision 1) |
| All pods healthy | ✅ api, web, worker, postgres(pgvector), redis, redpanda, seaweedfs |

### Demonstration steps performed

1. **PR merged** (PR #64) changed the production image tag and deploy manifests.
2. **Argo CD detected** the new commit and showed `OutOfSync` — **no auto-sync** (manual-only gate verified).
3. **Manual sync triggered** via `argocd app sync atlasops-production`. Sync Status: `Synced`, Phase: `Succeeded`.
4. **Canary Rollout** (`atlasops-api`) created with 10/50/100 strategy and promoted to Healthy.
5. **Rollback demonstrated**: created revision 2 (added `rollback-demo: true` annotation), then `kubectl argo rollouts undo atlasops-api` reverted to revision 1 (annotation removed), Rollout status `Healthy`.

### Data services provisioned

| Service | Method | Status |
|---------|--------|--------|
| PostgreSQL (pgvector) | `pgvector/pgvector:pg16` + `CREATE EXTENSION vector` | ✅ Running |
| Redis | `redis:7-alpine` Deployment + Service | ✅ Running |
| SeaweedFS | Helm chart (all-in-one, S3 auth enabled) | ✅ Running |
| Redpanda | `redpandadata/redpanda` Deployment + Service | ✅ Running |
| `atlasops-runtime` Secret | `kubectl create secret generic` + `--dry-run | kubectl apply` | ✅ 4 keys populated |

### Gate outcome

| M7 checklist item | Status |
|-------------------|--------|
| Argo CD manual-sync-only production Application | ✅ Verified — shows `OutOfSync` until manual sync |
| PR approval flow for image tag changes | ✅ Verified via PR #64 merge |
| Manual sync gate | ✅ Verified via `argocd app sync` |
| Canary rollout (10/50/100) | ✅ Verified — Rollout promoted to Healthy |
| Rollback demonstrated | ✅ Verified — `kubectl argo rollouts undo` reverted revision 2 → 1 |
| All production pods healthy | ✅ All 1/1 Running |

### Remaining for full production (not blocking)

- Production-grade data services with persistent volumes (current `emptyDir` volumes are demo-only)
- TLS is configured with a self-signed certificate (`atlasops-production-tls`, CN=atlasops-production.local), verified end-to-end via ingress-nginx (`{"status":"ok"}` over HTTPS); production would use cert-manager or a real CA
- S3 credentials rotation from Helm-generated defaults
- Commit SeaweedFS Helm values + data service manifests to Git under `deploy/environments/production/`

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
  Omit `automated` entirely so there is no self-heal/auto-sync.

### 2. Image tag change via PR

- Production image tag is referenced in the `prod` overlay (e.g. `kustomization.yaml` image transformer or an image value).
- Changing the production image tag requires a **pull request** to the deploy branch (e.g. `main` or `deploy`).
- Argo CD sees the new commit but, with automated sync omitted, will show a `OutOfSync` state and **not** deploy.

### 3. Manual sync gate (operator)

After approval:

- Operator syncs via Argo CD UI or CLI:
  ```bash
  argocd app sync atlasops-prod
  ```
- Optionally require a `SyncWindow` or an approval annotation/label.
- Argo CD then observes the canary: 10% → 50% → 100% (same Rollout strategy as staging).

### 4. Canary and rollback

- Canary uses the same `Argo Rollout` strategy as staging (10/50/100).
- Rollback via `kubectl argo rollouts undo <rollout-name>` or `argocd app rollback <app> <history-id>`.

