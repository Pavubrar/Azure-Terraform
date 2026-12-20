output "api_egress" { value = try(azurerm_linux_web_app.api[0].outbound_ip_addresses, null) }
output "api_identity" { value = try(azurerm_linux_web_app.api[0].identity[0].principal_id, null) }
output "api_name" { value = try(azurerm_linux_web_app.api[0].name, null) }
output "sql_host" { value = try(azurerm_mssql_server.lab[0].fully_qualified_domain_name, null) }
output "registry" { value = azurerm_container_registry.lab.name }
output "vault" { value = azurerm_key_vault.api.name }
output "sql_identities" { value = { for k, v in azurerm_user_assigned_identity.runtime : k => v.name } }
