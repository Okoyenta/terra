variable "env" {
  type        = string
  description = "Environment the server belongs to: prod, uat or dev."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "role" {
  type        = string
  description = "Server role, the key of its entry in the stack's servers list (data-model.md Servers list.key); also the role tag."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.role))
    error_message = "role must be 2-21 lower-case letters, digits or hyphens, starting with a letter."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the environment's compartment."

  validation {
    condition     = startswith(var.compartment_id, "ocid1.compartment.")
    error_message = "compartment_id must be a compartment OCID."
  }
}

variable "availability_domain" {
  type        = string
  description = "Availability domain name to create the server in. Ignored after creation, so a capacity retry that moved it never shows as drift (research R3, R7)."

  validation {
    condition     = length(var.availability_domain) > 0
    error_message = "availability_domain must not be empty."
  }
}

variable "ocpus" {
  type        = number
  description = "Arm cores (data-model.md Servers list.ocpus): whole, 1 to 4."

  validation {
    condition     = var.ocpus == floor(var.ocpus) && var.ocpus >= 1 && var.ocpus <= 4
    error_message = "ocpus must be a whole number from 1 to 4."
  }
}

variable "memory_gb" {
  type        = number
  description = "Memory in GB (data-model.md Servers list.memory_gb): whole, from ocpus to 64 x ocpus (the A1.Flex ratio)."

  validation {
    condition     = var.memory_gb == floor(var.memory_gb) && var.memory_gb >= var.ocpus && var.memory_gb <= 64 * var.ocpus
    error_message = "memory_gb must be a whole number from ocpus to 64 x ocpus."
  }
}

variable "boot_gb" {
  type        = number
  description = "Boot volume in GB (data-model.md Servers list.boot_gb): whole, 50 to 200 (OCI's minimum boot volume is 50 GB). Boot volumes can grow but never shrink."

  validation {
    condition     = var.boot_gb == floor(var.boot_gb) && var.boot_gb >= 50 && var.boot_gb <= 200
    error_message = "boot_gb must be a whole number from 50 to 200 (OCI's minimum boot volume)."
  }
}

variable "subnet_id" {
  type        = string
  description = "OCID of the private subnet the server's VNIC goes in."

  validation {
    condition     = startswith(var.subnet_id, "ocid1.subnet.")
    error_message = "subnet_id must be a subnet OCID."
  }
}

variable "nsg_ids" {
  type        = list(string)
  description = "Network security group OCIDs for the VNIC (internal always; db-client when the entry says so)."

  validation {
    condition     = length(var.nsg_ids) >= 1 && length(var.nsg_ids) <= 5 && alltrue([for n in var.nsg_ids : startswith(n, "ocid1.networksecuritygroup.")])
    error_message = "nsg_ids must hold 1 to 5 network security group OCIDs."
  }
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Public SSH keys for the ubuntu user at first boot only; after that pons owns keys (research R9)."

  validation {
    condition = length(var.ssh_public_keys) >= 1 && alltrue([
      for k in var.ssh_public_keys : (startswith(k, "ssh-ed25519 ") || startswith(k, "ssh-rsa ")) && !strcontains(k, "PRIVATE KEY")
    ])
    error_message = "ssh_public_keys must hold at least one ssh-ed25519 or ssh-rsa public key, never a private key."
  }
}

variable "region" {
  type        = string
  description = "Region identifier, used by the boot step to reach the vault."

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+-[0-9]+$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "token_secret_id" {
  type        = string
  description = "OCID of the vault secret that holds this server's tunnel token. The boot step reads it with the instance identity; the token itself is never passed in (constitution VII)."

  validation {
    condition     = startswith(var.token_secret_id, "ocid1.vaultsecret.")
    error_message = "token_secret_id must be a vault secret OCID."
  }
}

variable "alarm_topic_id" {
  type        = string
  description = "OCID of the notification topic the server's alarms send to."

  validation {
    condition     = startswith(var.alarm_topic_id, "ocid1.onstopic.")
    error_message = "alarm_topic_id must be a notification topic OCID."
  }
}

variable "alarm_thresholds" {
  type = object({
    cpu_percent    = optional(number, 80)
    memory_percent = optional(number, 90)
  })
  description = "Mean CPU and memory use (percent over 15 minutes) above which the WARNING alarms fire (research R10)."
  default     = {}

  validation {
    condition = (
      var.alarm_thresholds.cpu_percent >= 1 && var.alarm_thresholds.cpu_percent <= 100 &&
      var.alarm_thresholds.memory_percent >= 1 && var.alarm_thresholds.memory_percent <= 100
    )
    error_message = "alarm thresholds must be between 1 and 100 percent."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `role` and `managed_by = terra` are added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
