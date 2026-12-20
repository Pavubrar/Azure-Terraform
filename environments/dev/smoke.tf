# Runs inside the same private environment. No SQL or registry identity required.
resource "azurerm_container_app_job" "health" {
  workload_profile_name        = "Consumption"
  count                        = var.enable_container_api ? 1 : 0
  name                         = "job-api-health"
  resource_group_name          = local.rg
  location                     = var.workload_region
  container_app_environment_id = azurerm_container_app_environment.jobs.id
  replica_timeout_in_seconds   = 120
  replica_retry_limit          = 0
  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }
  template {
    container {
      name    = "check"
      image   = "docker.io/curlimages/curl@sha256:935d9100e9ba842cdb060de42472c7ca90cfe9a7c96e4dacb55e79e560b3ff40"
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["curl"]
      args    = ["--fail-early", "--fail", "--silent", "--show-error", "--max-time", "20", "--retry", "1", "https://${azurerm_container_app.api[0].ingress[0].fqdn}/health", "https://${azurerm_container_app.api[0].ingress[0].fqdn}/health/db"]
    }
  }
}
