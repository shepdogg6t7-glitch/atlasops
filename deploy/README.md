# GitOps deployment

Argo CD manages the resources under `deploy/`. The public repository is read
from `main`; the root Application is bootstrapped once after this change is
merged:

```sh
export PATH="$HOME/.local/bin:$PATH"
kubectl apply -f deploy/argocd/root-application.yaml
kubectl -n argocd get applications
```

`atlasops-staging` automatically syncs and prunes the `staging` overlay into
the existing `atlasops` namespace. It uses the local Compose-backed data
services, `atlasops-runtime`, and `atlasops-tls` already provisioned for M6.
The first sync scales the M6 API Deployment to zero before creating its
replacement Rollout. The existing Ingress continues to route API paths to the
stable API Service and `/` to the web Service. The Rollout pauses at 10% and
50% so each canary step can be inspected before promotion.
Argo CD ignores the API Services' controller-managed selectors and the
Rollouts-created canary Ingress, avoiding reconciliation conflicts.

To release an image, open and merge a PR that changes the `newTag` values in
the target environment's `kustomization.yaml` to a tag published by CI, such
as `sha-<short-commit>`. Staging syncs the merged tag change automatically.
Watch and promote the API canary with:

```sh
kubectl argo rollouts get rollout atlasops-api -n atlasops --watch
kubectl argo rollouts promote atlasops-api -n atlasops
kubectl argo rollouts promote atlasops-api -n atlasops
```

Each promotion advances one paused step. To roll back, open a PR restoring the
previous image tag in the staging overlay; after merge, Argo CD syncs that
revision and Argo Rollouts returns the stable Service to the previous image.
After the first successful staging sync, remove
`legacy-api-deployment.yaml` in a PR; Argo CD will prune the zero-replica
Deployment.

`atlasops-production` targets a separate namespace and has no automated sync.
An operator must review the pending revision and manually sync the Argo CD
Application to approve a release. Before production's first sync, provision
an independent `atlasops-runtime` Secret, `atlasops-production-tls` Secret,
and production data-service endpoints in `atlasops-production`. These values
and services are intentionally not copied from the local staging environment
or stored in Git. The production overlay expects the service names `postgres`,
`redis`, `seaweedfs`, and `redpanda`.
