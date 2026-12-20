terraform {
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state"
    storage_account_name = "sttfdevf1c8973186b0"
    container_name       = "tfstate"
    key                  = "migration/dev.tfstate"
    use_azuread_auth     = true
  }
}
