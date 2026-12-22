provider "kind" {}

resource "kind_cluster" "local" {
  name           = "atlasops-local"
  wait_for_ready = true
}

output "context_name" {
  description = "kubectl context for the local AtlasOps cluster"
  value       = kind_cluster.local.context_name
}
