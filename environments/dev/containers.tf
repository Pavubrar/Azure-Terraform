variable "api_digest" {
  type    = string
  default = ""
  validation {
    condition     = !var.enable_container_api || can(regex("^sha256:[0-9a-f]{64}$", var.api_digest))
    error_message = "Pin the published API digest first."
  }
}
variable "enable_container_api" {
  type    = bool
  default = false
}
variable "image_digest" {
  type    = string
  default = ""
  validation {
    condition     = !(var.enable_container_api || var.enable_container_job) || can(regex("^sha256:[0-9a-f]{64}$", var.image_digest))
    error_message = "Set image_digest from the published bookshelf-api manifest before enabling workloads."
  }
}
locals {
  image = "${azurerm_container_registry.lab.login_server}/bookshelf-api@${var.image_digest}"
}
resource "azurerm_container_app" "api" {
  workload_profile_name        = "Consumption"
  count                        = var.enable_container_api ? 1 : 0
  name                         = "api-migration"
  resource_group_name          = local.rg
  container_app_environment_id = azurerm_container_app_environment.jobs.id
  depends_on                   = [azurerm_role_assignment.pull, azurerm_mssql_virtual_network_rule.aca, azurerm_role_assignment.jwt, azurerm_role_assignment.uploads]
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.runtime["api"].id]
  }
  registry {
    server   = azurerm_container_registry.lab.login_server
    identity = azurerm_user_assigned_identity.runtime["api"].id
  }
  lifecycle {
    # Terraform sets the initial image. The locked release pipeline owns later API revisions.
    # Release pipeline owns the stable/candidate split after initial provisioning.
    ignore_changes = [template[0].container[0].image, ingress[0].traffic_weight, template[0].revision_suffix]
    precondition {
      condition     = var.enable_database && !var.enable_app_service && var.enable_data_storage
      error_message = "Enable SQL. The container API also needs storage and App Service disabled."
    }
  }
  secret {
    name                = "jwt-key"
    identity            = azurerm_user_assigned_identity.runtime["api"].id
    key_vault_secret_id = "${azurerm_key_vault.api.vault_uri}secrets/jwt-key"
  }
  revision_mode = "Multiple"
  ingress {
    external_enabled = false
    target_port      = 8080
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  template {
    revision_suffix = "baseline"
    min_replicas    = 0
    max_replicas    = 1
    container {
      liveness_probe {
        transport               = "HTTP"
        port                    = 8080
        path                    = "/live"
        interval_seconds        = 15
        timeout                 = 4
        failure_count_threshold = 4
      }
      readiness_probe {
        transport               = "HTTP"
        port                    = 8080
        path                    = "/health/db"
        interval_seconds        = 15
        timeout                 = 8
        failure_count_threshold = 4
      }
      name   = "api"
      image  = "${azurerm_container_registry.lab.login_server}/bookshelf-api@${var.api_digest}"
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "RunMigrations"
        value = "false"
      }
      env {
        name  = "ConnectionStrings__DefaultConnection"
        value = "${local.sql}User Id=${azurerm_user_assigned_identity.runtime["api"].client_id};"
      }
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.runtime["api"].client_id
      }
      env {
        name        = "Jwt__Key"
        secret_name = "jwt-key"
      }
      env {
        name  = "Jwt__Issuer"
        value = "bookshelf-api"
      }
      env {
        name  = "Jwt__Audience"
        value = "bookshelf-client"
      }
      env {
        name  = "AzureStorage__AccountName"
        value = azurerm_storage_account.data[0].name
      }
      env {
        name  = "AzureStorage__ContainerName"
        value = "uploads"
      }

    }
  }
}
resource "azurerm_container_app_job" "migration" {
  workload_profile_name        = "Consumption"
  count                        = var.enable_container_job ? 1 : 0
  name                         = "job-migration"
  resource_group_name          = local.rg
  container_app_environment_id = azurerm_container_app_environment.jobs.id
  depends_on                   = [azurerm_role_assignment.pull, azurerm_mssql_virtual_network_rule.aca]
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.runtime["migration"].id]
  }
  registry {
    server   = azurerm_container_registry.lab.login_server
    identity = azurerm_user_assigned_identity.runtime["migration"].id
  }
  lifecycle {
    precondition {
      condition     = var.enable_database
      error_message = "Enable SQL. The container API also needs storage and App Service disabled."
    }
  }
  location                   = var.workload_region
  replica_timeout_in_seconds = 600
  replica_retry_limit        = 0
  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }
  template {
    container {
      name   = "job"
      image  = local.image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "RunMigrations"
        value = "true"
      }
      env {
        name  = "ConnectionStrings__DefaultConnection"
        value = "${local.sql}User Id=${azurerm_user_assigned_identity.runtime["migration"].client_id};"
      }
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.runtime["migration"].client_id
      }

    }
  }
}
