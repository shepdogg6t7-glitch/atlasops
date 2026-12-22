# Local kind cluster

This OpenTofu configuration provisions a local, single-node kind cluster for
AtlasOps. It manages the cluster only; Kubernetes workloads are covered by the
next roadmap milestone.

Requirements: Docker Engine running and OpenTofu `1.13.12` (pinned in
`.opentofu-version`).

From the repository root:

```sh
tofu -chdir=infra init
tofu -chdir=infra plan
tofu -chdir=infra apply
```

The `context_name` output is the kubectl context created by kind. Remove the
local cluster with:

```sh
tofu -chdir=infra destroy
```

State is local to this checkout and should not be committed.
