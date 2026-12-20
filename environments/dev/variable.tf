variable "enable_vm" {
  type    = bool
  default = false
}

variable "enable_app_service" {
  type    = bool
  default = false
}

variable "enable_database" {
  type    = bool
  default = false
}

variable "enable_container_job" {
  type    = bool
  default = false
}

variable "enable_data_storage" {
  type    = bool
  default = false
}

variable "sql_admin_name" {
  type    = string
  default = ""
}

variable "sql_admin_object_id" {
  type    = string
  default = ""
}

variable "vm_public_key" {
  validation {
    condition     = !var.enable_vm || startswith(var.vm_public_key, "ssh-")
    error_message = "Provide an SSH public key for the VM."
  }
  type    = string
  default = ""
}


variable "sql_allowed_ips" {
  type    = list(string)
  default = []
}

variable "workload_region" {
  type        = string
  description = "Shared region for SQL, its service endpoint, and the Container Apps environment."
}
