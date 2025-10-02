variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
  default     = "rg-amd-sev-snp"
}


variable "location" {
  type        = string
  description = "Azure region to deploy resources"
  default     = "East US"
}


variable "admin_username" {
  type        = string
  description = "Admin username for the VM"
  default     = "adminuser"
}


variable "admin_password" {
  type        = string
  description = "Admin password for the VM"
  default     = "P@ssw0rd1234"
}

variable "subscription_id" {
  type        = string
  description = "Azure subscription ID"
  default     = "your-subscription-id-here"
}
