terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~>4.47.0"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id = var.subscription_id
}

resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
}

resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-confidential-vm"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  address_space       = ["10.0.0.0/16"]
}



# Subnet
resource "azurerm_subnet" "subnet" {
  name                 = "subnet-confidential-vm"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}


# Network Interface
resource "azurerm_network_interface" "nic" {
  name                = "nic-confidential-vm"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name


  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
  }
}


# Key Vault
resource "azurerm_key_vault" "kv" {
  name                = "kv-confidential-demo-vm"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku_name            = "standard"
  tenant_id           = data.azurerm_client_config.current.tenant_id
  purge_protection_enabled = true
  soft_delete_retention_days = 90
}

# Access policy for current user/service principal
resource "azurerm_key_vault_access_policy" "current_user" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  key_permissions = [
    "Get",
    "List",
    "Create",
    "Delete",
    "Update",
    "Import",
    "Backup",
    "Restore",
    "Recover",
    "Purge",
    "GetRotationPolicy",
    "SetRotationPolicy",
  ]

  secret_permissions = [
    "Get",
    "List",
    "Set",
    "Delete",
    "Backup",
    "Restore",
    "Recover",
    "Purge",
  ]
}

# Key Vault Key
resource "azurerm_key_vault_key" "key" {
  name         = "key-confidential-vm"
  key_vault_id = azurerm_key_vault.kv.id
  key_type     = "RSA"
  key_size     = 2048
  key_opts     = ["decrypt", "encrypt", "sign", "verify", "unwrapKey", "wrapKey"]
  
  depends_on = [azurerm_key_vault_access_policy.current_user]
}

# User-assigned identity for disk encryption set
resource "azurerm_user_assigned_identity" "des_identity" {
  name                = "des-identity"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

resource "azurerm_disk_encryption_set" "des" {
  name             = "des-confidential-vm"
  resource_group_name = azurerm_resource_group.rg.name
  location         = azurerm_resource_group.rg.location
  key_vault_key_id = azurerm_key_vault_key.key.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.des_identity.id]
  }

  encryption_type = "ConfidentialVmEncryptedWithCustomerKey"
  
  depends_on = [azurerm_key_vault_key.key, azurerm_user_assigned_identity.des_identity]
}

# Access policy for disk encryption set
resource "azurerm_key_vault_access_policy" "des_kv_access" {
  key_vault_id = azurerm_key_vault.kv.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_user_assigned_identity.des_identity.principal_id

  key_permissions = [
    "Get",
    "WrapKey",
    "UnwrapKey",
    "Update",
    "Create",
    "Delete",
    "List",
    "Recover",
    "Purge",
    "Sign",
    "Verify",
    "Encrypt",
    "Decrypt",
    "GetRotationPolicy",
    "SetRotationPolicy",
  ]
  
  depends_on = [azurerm_disk_encryption_set.des]
}

output "name" {
  value = azurerm_key_vault_key.key.id
}

# Confidential Linux VM
resource "azurerm_linux_virtual_machine" "vm" {
  name                            = "confidential-vm"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  size                            = "Standard_DC2ads_v5"
  network_interface_ids           = [azurerm_network_interface.nic.id]
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false
  secure_boot_enabled = true
  vtpm_enabled = true

  os_disk {
    name                   = "osdisk-confidential-vm"
    caching                = "ReadWrite"
    storage_account_type   = "Standard_LRS" # cheaper disk
    secure_vm_disk_encryption_set_id = azurerm_disk_encryption_set.des.id
    security_encryption_type = "DiskWithVMGuestState" # Use SEV-SNP encryption
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-confidential-vm-focal"
    sku       = "20_04-lts-cvm"
    version   = "latest"
  }
  
  depends_on = [azurerm_key_vault_access_policy.des_kv_access]
}

data "azurerm_client_config" "current" {}