#!/usr/bin/env bash
set -euo pipefail

namespace=atlasops
network=atlasops_default

sync_endpoint() {
  local service="$1"
  local port="$2"
  local container
  local ip

  container="$(docker compose -p atlasops ps -q "$service")"
  if [[ -z "$container" ]]; then
    printf 'Compose service %s is not running\n' "$service" >&2
    return 1
  fi

  ip="$(docker inspect --format='{{with index .NetworkSettings.Networks "atlasops_default"}}{{.IPAddress}}{{end}}' "$container")"
  if [[ -z "$ip" ]]; then
    printf 'Compose service %s is not attached to %s\n' "$service" "$network" >&2
    return 1
  fi

  kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: ${service}
  namespace: ${namespace}
spec:
  ports:
    - name: ${service}
      port: ${port}
      protocol: TCP
      targetPort: ${port}
  type: ClusterIP
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: ${service}-compose
  namespace: ${namespace}
  labels:
    endpointslice.kubernetes.io/managed-by: atlasops.local/compose-sync
    kubernetes.io/service-name: ${service}
addressType: IPv4
endpoints:
  - addresses:
      - ${ip}
    conditions:
      ready: true
ports:
  - name: ${service}
    port: ${port}
    protocol: TCP
EOF
}

sync_endpoint postgres 5432
sync_endpoint redis 6379
sync_endpoint seaweedfs 8333
sync_endpoint redpanda 9092
