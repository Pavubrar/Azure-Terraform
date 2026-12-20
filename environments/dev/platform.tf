# Stage 1. Build this before pushing the first image.
data "azurerm_client_config" "current" {}
resource "azurerm_container_registry" "lab" {
  name                = "acrbooks${local.suffix}"
  resource_group_name = local.rg
  location            = local.region
  sku                 = "Basic"
  admin_enabled       = false
}
resource "azurerm_key_vault" "api" {
  name                       = "kv-books-${local.suffix}"
  location                   = local.region
  resource_group_name        = local.rg
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  enable_rbac_authorization  = true
  soft_delete_retention_days = 7
}
# Separate pull identities let only the API resolve its signing key.
resource "azurerm_user_assigned_identity" "runtime" {
  for_each            = toset(["api", "migration"])
  name                = "id-books-${each.key}"
  location            = local.region
  resource_group_name = local.rg
}
resource "azurerm_role_assignment" "pull" {
  for_each                         = azurerm_user_assigned_identity.runtime
  scope                            = azurerm_container_registry.lab.id
  principal_id                     = each.value.principal_id
  role_definition_name             = "AcrPull"
  skip_service_principal_aad_check = true
}
resource "azurerm_role_assignment" "jwt" {
  scope                            = azurerm_key_vault.api.id
  principal_id                     = azurerm_user_assigned_identity.runtime["api"].principal_id
  role_definition_name             = "Key Vault Secrets User"
  skip_service_principal_aad_check = true
}
resource "azurerm_role_assignment" "uploads" {
  count                            = var.enable_data_storage ? 1 : 0
  scope                            = azurerm_storage_account.data[0].id
  principal_id                     = azurerm_user_assigned_identity.runtime["api"].principal_id
  role_definition_name             = "Storage Blob Data Contributor"
  skip_service_principal_aad_check = true
}
# Retain the original Canada Central network from the partial Apply. No workload uses it.
resource "azurerm_virtual_network" "aca" {
  name                = "vnet-books"
  location            = local.region
  resource_group_name = local.rg
  address_space       = ["10.72.0.0/16"]
}
resource "azurerm_subnet" "aca" {
  name                 = "snet-aca"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.aca.name
  address_prefixes     = ["10.72.0.0/23"]
  service_endpoints    = ["Microsoft.Sql"]
}
# SQL service endpoints are regional. Keep the new compute and SQL in the same region.
resource "azurerm_virtual_network" "workloads" {
  name                = "vnet-books-east"
  location            = var.workload_region
  resource_group_name = local.rg
  address_space       = ["10.73.0.0/16"]
}
resource "azurerm_subnet" "workloads" {
  name                 = "snet-aca-east"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.workloads.name
  address_prefixes     = ["10.73.0.0/23"]
  service_endpoints    = ["Microsoft.Sql"]

  delegation {
    name = "container-apps"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}
resource "azurerm_mssql_virtual_network_rule" "aca" {
  count     = var.enable_database ? 1 : 0
  name      = "allow-aca-subnet"
  server_id = azurerm_mssql_server.lab[0].id
  subnet_id = azurerm_subnet.workloads.id
}
resource "azurerm_container_app_environment" "jobs" {
  # Preserve the infrastructure group Azure assigned on the first deployment.
  infrastructure_resource_group_name = "ME_cae-migration_${local.rg}_${var.workload_region}"
  name                               = "cae-migration"
  location                           = var.workload_region
  resource_group_name                = local.rg
  infrastructure_subnet_id           = azurerm_subnet.workloads.id
  internal_load_balancer_enabled     = true
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

# The bootstrap administrator created these principals before delegating RBAC.
# Import preserves their IDs, which are pinned in the delegation condition.
import {
  for_each = toset(["api", "migration"])
  to       = azurerm_user_assigned_identity.runtime[each.key]
  id       = "${data.azurerm_resource_group.lab.id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-books-${each.key}"
}
