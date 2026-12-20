# The legacy VM requires its network and a public SSH key only when enabled.
module "network" {
  count               = var.enable_vm ? 1 : 0
  source              = "../../modules/network"
  vnet_name           = "dev-vnet"
  resource_group_name = local.rg
  location            = local.region
}
module "vm" {
  count               = var.enable_vm ? 1 : 0
  source              = "../../modules/vm"
  vm_name             = "mgmt-vm"
  location            = local.region
  resource_group_name = local.rg
  subnet_id           = module.network[0].vm_subnet_id
  admin_username      = "azureuser"
  public_key          = var.vm_public_key
}
