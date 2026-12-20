variable "enable_container_api" {
  type    = bool
  default = false
}
variable "api_image" {
  type    = string
  default = ""
}
# Optional pre-authorized pull identity for private ACR. SQL uses system identities.
variable "acr_pull_identity_id" {
  type    = string
  default = ""
}
locals {
  use_aca = var.enable_container_api || var.enable_container_job
  pull    = var.acr_pull_identity_id != "" ? [var.acr_pull_identity_id] : []
  sql     = var.enable_database ? "Server=tcp:${azurerm_mssql_server.lab[0].fully_qualified_domain_name},1433;Database=${azurerm_mssql_database.lab[0].name};Authentication=Active Directory Managed Identity;Encrypt=True;TrustServerCertificate=False;" : ""
}
resource "azurerm_container_app_environment" "jobs" {
  count               = local.use_aca ? 1 : 0
  name                = "cae-migration"
  location            = local.region
  resource_group_name = local.rg
  lifecycle {
    precondition {
      condition     = var.enable_database && !(var.enable_app_service && var.enable_container_api)
      error_message = "Enable SQL and select a single API host."
    }
  }
}
resource "azurerm_container_app" "api" {
  count                        = var.enable_container_api ? 1 : 0
  name                         = "api-migration"
  resource_group_name          = local.rg
  container_app_environment_id = azurerm_container_app_environment.jobs[0].id
  identity {
    type         = length(local.pull) == 0 ? "SystemAssigned" : "SystemAssigned, UserAssigned"
    identity_ids = local.pull
  }
  dynamic "registry" {
    for_each = local.pull
    content {
      server   = split("/", var.api_image)[0]
      identity = registry.value
    }
  }
  lifecycle {
    precondition {
      condition     = can(regex("^.+@sha256:[0-9a-f]{64}$", var.api_image))
      error_message = "Set api_image to a verified image pinned by digest."
    }
  }
  revision_mode = "Single"
  ingress {
    external_enabled = false
    target_port      = 8080
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  template {
    min_replicas = 0
    max_replicas = 1
    container {
      name   = "api"
      image  = var.api_image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "RunMigrations"
        value = "false"
      }
      env {
        name  = "ConnectionStrings__DefaultConnection"
        value = local.sql
      }
    }
  }
}
resource "azurerm_container_app_job" "migration" {
  count                        = var.enable_container_job ? 1 : 0
  name                         = "job-migration"
  resource_group_name          = local.rg
  container_app_environment_id = azurerm_container_app_environment.jobs[0].id
  identity {
    type         = length(local.pull) == 0 ? "SystemAssigned" : "SystemAssigned, UserAssigned"
    identity_ids = local.pull
  }
  dynamic "registry" {
    for_each = local.pull
    content {
      server   = split("/", var.job_image)[0]
      identity = registry.value
    }
  }
  lifecycle {
    precondition {
      condition     = can(regex("^.+@sha256:[0-9a-f]{64}$", var.job_image))
      error_message = "Set job_image to a verified image pinned by digest."
    }
  }
  location                   = local.region
  replica_timeout_in_seconds = 600
  replica_retry_limit        = 0
  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }
  template {
    container {
      name   = "job"
      image  = var.job_image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "RunMigrations"
        value = "true"
      }
      env {
        name  = "ConnectionStrings__DefaultConnection"
        value = local.sql
      }
    }
  }
}
