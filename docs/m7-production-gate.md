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

Record after the production gate is exercised:

| Item | Value |
|------|-------|
| Production image tag change PR | <link> |
| Reviewer approvals | <n> |
| Argo CD Application | atlasops-prod |
| Sync trigger (manual) | <timestamp / operator> |
| Canary steps observed | 10% → 50% → 100% |
| Rollback demonstrated | <yes/no, revision> |
| Argo CD history ID | <id> |

## Rollout order

1. Provision prod cluster/namespace and secrets (pending infra).
2. Create `atlasops-prod` Application (manual sync).
3. Verify `OutOfSync` after a tag-change PR merge (no auto-sync).
4. Execute manual sync + canary.
5. Demonstrate rollback.
6. Mark the M7 checkbox complete with evidence links.
