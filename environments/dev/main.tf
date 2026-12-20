# Bootstrap owns the groups. The deployment identity only needs access inside the lab.
data "azurerm_resource_group" "lab" {
  name = "rg-migration-dev"
}
locals {
  sql    = var.enable_database ? "Server=tcp:${azurerm_mssql_server.lab[0].fully_qualified_domain_name},1433;Database=${azurerm_mssql_database.lab[0].name};Authentication=Active Directory Managed Identity;Encrypt=True;TrustServerCertificate=False;" : ""
  rg     = data.azurerm_resource_group.lab.name
  region = data.azurerm_resource_group.lab.location
  suffix = substr(md5(data.azurerm_resource_group.lab.id), 0, 10)
}
# SQL Basic includes its own data and backup storage.
resource "azurerm_mssql_server" "lab" {
  count               = var.enable_database ? 1 : 0
  name                = "sql-migrate-ce-${local.suffix}"
  resource_group_name = local.rg
  location            = var.workload_region
  version             = "12.0"
  minimum_tls_version = "1.2"
  azuread_administrator {
    login_username              = var.sql_admin_name
    object_id                   = var.sql_admin_object_id
    azuread_authentication_only = true
  }
}
resource "azurerm_mssql_database" "lab" {
  count                = var.enable_database ? 1 : 0
  name                 = "BookApp"
  server_id            = azurerm_mssql_server.lab[0].id
  sku_name             = "Basic"
  storage_account_type = "Local"
}
# Optional private blobs for migration files or exports. No automatic SQL export.
resource "azurerm_storage_account" "data" {
  count                           = var.enable_data_storage ? 1 : 0
  name                            = "stmigrate${local.suffix}"
  resource_group_name             = local.rg
  location                        = local.region
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  shared_access_key_enabled       = false
  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
}
resource "azurerm_service_plan" "api" {
  count               = var.enable_app_service ? 1 : 0
  name                = "asp-migration"
  resource_group_name = local.rg
  location            = local.region
  os_type             = "Linux"
  sku_name            = "B1"
}
resource "azurerm_linux_web_app" "api" {
  count                                          = var.enable_app_service ? 1 : 0
  name                                           = "api-migrate-${local.suffix}"
  resource_group_name                            = local.rg
  location                                       = local.region
  service_plan_id                                = azurerm_service_plan.api[0].id
  https_only                                     = true
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  identity { type = "SystemAssigned" }
  site_config {
    always_on  = false
    ftps_state = "Disabled"
    application_stack { dotnet_version = "8.0" }
  }
  app_settings = var.enable_database ? {
    ConnectionStrings__DefaultConnection = local.sql
  } : {}
}
# Supply verified workload egress addresses after the first deployment.
resource "azurerm_mssql_firewall_rule" "api" {
  count            = var.enable_database ? length(var.sql_allowed_ips) : 0
  name             = "api-${count.index}"
  server_id        = azurerm_mssql_server.lab[0].id
  start_ip_address = var.sql_allowed_ips[count.index]
  end_ip_address   = var.sql_allowed_ips[count.index]
}
