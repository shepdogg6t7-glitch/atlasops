# Local kind cluster

This OpenTofu configuration provisions a local, single-node kind cluster for
AtlasOps, maps ingress ports 80/443 to loopback, and loads the locally built API
and web images. The API image also runs the worker. Kubernetes Services and
EndpointSlices connect the app to the Compose data services.

Requirements: Docker Engine running and OpenTofu `1.13.12` (pinned in
`.opentofu-version`).

For the complete Kubernetes rollout, including Compose-backed data services,
Kustomize manifests, and local secret setup, see
[kubernetes/README.md](./kubernetes/README.md).

The rollout guide builds both local images before applying OpenTofu resources,
starts the Compose data services before cluster creation, and synchronizes their
container IPs into Kubernetes Services and EndpointSlices.

```sh
tofu -chdir=infra init
tofu -chdir=infra plan
```

The `context_name` output is the kubectl context created by kind. Remove the
local cluster with `tofu -chdir=infra destroy` after removing its workloads.

OpenTofu's local kubeconfig is written to `infra/atlasops-local-config` and is
ignored by Git. State is local to this checkout and should not be committed.
