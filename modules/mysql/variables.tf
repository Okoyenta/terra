# Inputs per specs/006-prod-mysql/contracts/mysql-module.md. There is deliberately no input for
# shape, storage, version, configuration, high availability or password: they are fixed in the
# module (spec 006 FR-001, FR-007, FR-013).

variable "env" {
  type        = string
  description = "Environment: prod, uat or dev. Names are <env>-mysql and <env>-mysql-storage."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "compartment_id" {
  type        = string
  description = "Compartment of the DB system, its admin secret and its alarm."

  validation {
    condition     = startswith(var.compartment_id, "ocid1.compartment.")
    error_message = "compartment_id must be a compartment OCID."
  }
}

variable "availability_domain" {
  type        = string
  description = "Availability domain of the DB system. Ignored after creation, so a change in the region's AD list never proposes a rebuild (research R2, R4)."

  validation {
    condition     = length(var.availability_domain) > 0
    error_message = "availability_domain must not be empty."
  }
}

variable "subnet_id" {
  type        = string
  description = "The private data subnet the DB system sits in (FR-002)."

  validation {
    condition     = startswith(var.subnet_id, "ocid1.subnet.")
    error_message = "subnet_id must be a subnet OCID."
  }
}

variable "subnet_cidr" {
  type        = string
  description = "IPv4 range of the data subnet, used to derive the fixed address (research R3)."

  validation {
    condition     = can(cidrhost(var.subnet_cidr, 20))
    error_message = "subnet_cidr must be an IPv4 range that can hold host 20."
  }
}

variable "host_number" {
  type        = number
  description = "Host part of the DB system's fixed address within the subnet; set once at creation (research R3)."
  default     = 20

  validation {
    condition     = var.host_number >= 2 && var.host_number <= 254 && floor(var.host_number) == var.host_number
    error_message = "host_number must be a whole number from 2 to 254."
  }
}

variable "nsg_ids" {
  type        = list(string)
  description = "Network security groups of the DB system: exactly one, the mysql NSG (FR-002, FR-011)."

  validation {
    condition     = length(var.nsg_ids) == 1 && alltrue([for id in var.nsg_ids : startswith(id, "ocid1.networksecuritygroup.")])
    error_message = "nsg_ids must hold exactly one NSG OCID: the mysql NSG."
  }
}

variable "maintenance_window_start" {
  type        = string
  description = "Weekly start of the 2-hour maintenance window, UTC, as '<day> <HH:MM>' in lower case (FR-008, research R6). The default is 06:00 in Lagos and Saturday night in the US."
  default     = "sun 05:00"

  validation {
    condition     = can(regex("^(mon|tue|wed|thu|fri|sat|sun) ([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window_start))
    error_message = "maintenance_window_start must look like 'sun 05:00': a lower-case three-letter day and a 24-hour UTC time."
  }
}

variable "backup_window_start" {
  type        = string
  description = "Daily start of the 30-minute backup window, UTC, HH:MM; before the maintenance window (research R5)."
  default     = "04:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window_start))
    error_message = "backup_window_start must be a 24-hour UTC time such as 04:00."
  }
}

variable "vault" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
  })
  description = "Where the admin secret pons-mysql-admin goes: the environment's compartment, vault and key."

  validation {
    condition = (
      startswith(var.vault.compartment_id, "ocid1.compartment.") &&
      startswith(var.vault.vault_id, "ocid1.vault.") &&
      startswith(var.vault.key_id, "ocid1.key.")
    )
    error_message = "vault needs a compartment, vault and key OCID."
  }
}

variable "alarm_topic_id" {
  type        = string
  description = "Notification topic the storage alarm sends to (FR-017)."

  validation {
    condition     = startswith(var.alarm_topic_id, "ocid1.onstopic.")
    error_message = "alarm_topic_id must be a notification topic OCID."
  }
}

variable "storage_alarm_percent" {
  type        = number
  description = "Storage use, in percent of the fixed 50 GB, at which the warning alarm fires (FR-017)."
  default     = 70

  validation {
    condition     = var.storage_alarm_percent >= 50 && var.storage_alarm_percent <= 95
    error_message = "storage_alarm_percent must be from 50 to 95, so the warning comes before the free storage is full."
  }
}

variable "contact_email" {
  type        = string
  description = "Where Oracle sends maintenance and upgrade notices for the DB system (research R10)."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.contact_email))
    error_message = "contact_email must be a valid email address."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `role = mysql` and `managed_by = terra` are added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
