provider "kind" {}

resource "kind_cluster" "local" {
  name           = "atlasops-local"
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      extra_port_mappings {
        container_port = 80
        host_port      = 18080
        listen_address = "127.0.0.1"
      }

      extra_port_mappings {
        container_port = 443
        host_port      = 18443
        listen_address = "127.0.0.1"
      }
    }
  }
}

resource "kind_load" "api" {
  image        = "atlasops-api:latest"
  cluster_name = kind_cluster.local.name
}

resource "kind_load" "web" {
  image        = "atlasops-web:k8s"
  cluster_name = kind_cluster.local.name
}

output "context_name" {
  description = "kubectl context for the local AtlasOps cluster"
  value       = kind_cluster.local.context_name
}
