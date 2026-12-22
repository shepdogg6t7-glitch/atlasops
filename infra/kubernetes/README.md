# Local Kubernetes rollout

The local overlay deploys the API, worker, and web app to kind. PostgreSQL,
Redis, SeaweedFS, and Redpanda remain in Docker Compose for this milestone. The
kind node joins Compose's `atlasops_default` network. A sync script reads the
running containers' IPs and creates Kubernetes Services and EndpointSlices;
the app pods then use ordinary cluster DNS names such as `postgres` and
`redpanda`.

## Build and create the cluster

Run these commands from the repository root. Start the data services first;
this creates the Docker network kind will join:

```sh
docker compose -p atlasops up -d postgres redis seaweedfs redpanda
docker compose -p atlasops build api worker
docker build \
  --build-arg NEXT_PUBLIC_API_BASE_URL=https://atlasops.local \
  --tag atlasops-web:k8s \
  --file apps/web/Dockerfile .
tofu -chdir=infra init
KIND_EXPERIMENTAL_DOCKER_NETWORK=atlasops_default tofu -chdir=infra apply
kubectl config use-context "$(tofu -chdir=infra output -raw context_name)"
```

The API and worker use the same `atlasops-api:latest` image. The web image is
built with the public API URL embedded for the local HTTPS ingress. The
OpenTofu `kind_load` resources load both images into kind.

The custom Docker network uses kind's experimental network override. It is
intended only for this local development setup.

If a cluster already exists on kind's default Docker network, destroy and
recreate it with the Compose network setting above before deploying. To load
rebuilt images that reuse the same tags, run
`tofu -chdir=infra apply -replace=kind_load.api -replace=kind_load.web`, then
restart the corresponding deployments with `kubectl rollout restart`.

## Create local-only secrets

Create the namespace before creating its secrets:

```sh
kubectl create namespace atlasops --dry-run=client -o yaml | kubectl apply -f -
bash infra/kubernetes/sync-compose-endpoints.sh
```

Run the sync script again whenever Compose recreates one of the data-service
containers, since its network IP may change.

Create `infra/kubernetes/overlays/local/runtime.env` on your machine with these
keys: `DATABASE_URL`, `JWT_SECRET`, `S3_ACCESS_KEY`, and `S3_SECRET_KEY`.
`DATABASE_URL` must use `postgres:5432/atlasops`; use the database credentials
from your local Compose configuration, URL-encoding any special characters in
the password. Use a random `JWT_SECRET` of at least 32 characters. Keep the
file private; it is ignored by Git.

```sh
kubectl create secret generic atlasops-runtime \
  --namespace atlasops \
  --from-env-file=infra/kubernetes/overlays/local/runtime.env \
  --dry-run=client -o yaml | kubectl apply -f -
```

Create a local self-signed certificate with `atlasops.local` as its subject
alternative name, then store it in the manually provisioned `atlasops-tls`
Secret:

```sh
mkdir -p secrets
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout secrets/atlasops.key \
  -out secrets/atlasops.crt \
  -subj "/CN=atlasops.local" \
  -addext "subjectAltName=DNS:atlasops.local"
kubectl create secret tls atlasops-tls \
  --namespace atlasops \
  --cert=secrets/atlasops.crt \
  --key=secrets/atlasops.key \
  --dry-run=client -o yaml | kubectl apply -f -
```

The certificate and key stay under the ignored `secrets/` directory. The
self-signed certificate will not be trusted automatically by browsers.

## Install ingress and the app

Install the pinned ingress-nginx kind manifest, then wait for its controller
before creating the Ingress:

```sh
kubectl apply -k infra/kubernetes/ingress-controller
kubectl -n ingress-nginx rollout status deployment/ingress-nginx-controller --timeout=180s
kubectl apply -k infra/kubernetes/overlays/local
kubectl -n atlasops rollout status deployment/atlasops-api --timeout=180s
kubectl -n atlasops rollout status deployment/atlasops-worker --timeout=180s
kubectl -n atlasops rollout status deployment/atlasops-web --timeout=180s
```

Resolve `atlasops.local` to `127.0.0.1` on the machine making the request. To
smoke-test without changing host resolution:

```sh
curl --insecure --resolve atlasops.local:443:127.0.0.1 https://atlasops.local/health
```

The worker has no Kubernetes Service because it consumes the Kafka queue and
does not accept inbound connections. Only the API and web app are exposed
through ClusterIP Services and the Ingress.
