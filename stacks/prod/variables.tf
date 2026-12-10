variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy (the root compartment); the prod compartment ai/prod is found under it by name."

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.")
    error_message = "tenancy_ocid must be a tenancy OCID (ocid1.tenancy....)."
  }
}

variable "region" {
  type        = string
  description = "Home region identifier, for example eu-frankfurt-1."

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+-[0-9]+$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "oci_profile" {
  type        = string
  description = "Profile in ~/.oci/config used to authenticate; CI writes the CI profile."
  default     = "DEFAULT"

  validation {
    condition     = length(var.oci_profile) > 0
    error_message = "oci_profile must not be empty."
  }
}

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account that owns the tunnels, Access applications and notifications."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "alert_email" {
  type        = string
  description = "The owner's email: receives alarms and alerts, and is the only person Cloudflare Access admits (spec 004 assumptions)."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "free_ocpus" {
  type        = number
  description = "Free Arm cores across prod servers (constitution II). Raise only after an invoice confirms a larger free allowance."
  default     = 2

  validation {
    condition     = var.free_ocpus == floor(var.free_ocpus) && var.free_ocpus >= 1 && var.free_ocpus <= 4
    error_message = "free_ocpus must be a whole number from 1 to 4."
  }
}

variable "free_memory_gb" {
  type        = number
  description = "Free Arm memory in GB across prod servers (constitution II). Raise only after an invoice confirms a larger free allowance."
  default     = 12

  validation {
    condition     = var.free_memory_gb == floor(var.free_memory_gb) && var.free_memory_gb >= 1 && var.free_memory_gb <= 24
    error_message = "free_memory_gb must be a whole number from 1 to 24."
  }
}

variable "free_storage_gb" {
  type        = number
  description = "Free boot and block volume GB across always-on servers (constitution II)."
  default     = 200

  validation {
    condition     = var.free_storage_gb == floor(var.free_storage_gb) && var.free_storage_gb >= 50 && var.free_storage_gb <= 200
    error_message = "free_storage_gb must be a whole number from 50 to 200."
  }
}

variable "availability_domain_offset" {
  type        = number
  description = "Moves new servers to the next availability domain. Set only by apply.yml's capacity retry (research R7); leave 0 everywhere else."
  default     = 0

  validation {
    condition     = contains([0, 1, 2], var.availability_domain_offset)
    error_message = "availability_domain_offset must be 0, 1 or 2."
  }
}

variable "sites_monitored" {
  type        = bool
  description = "Turns the outside uptime monitors of the public sites on. False (paused) until pons serves the sites; the pons brief that serves them sets it (spec 004 FR-022)."
  default     = false
}

variable "monitoring_heartbeat_enabled" {
  type        = bool
  description = "Turns the outside heartbeat of prod's monitoring on. False (paused) until pons's Alertmanager sends signals; PR 3 of spec 009 sets it. Changes only the heartbeat's paused state, in place: its address stays the same, so pons needs no change."
  default     = false
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Leave null (normal use): the public keys in stacks/prod/keys/*.pub are used. Tests set it."
  default     = null
}

variable "mysql_maintenance_window_start" {
  type        = string
  description = "Weekly start of the main database's 2-hour maintenance window, UTC, as '<day> <HH:MM>' in lower case. sun 05:00 is 06:00 in Lagos and Saturday night in the US (spec 006 clarification, FR-008). Runbook mysql-maintenance."
  default     = "sun 05:00"

  validation {
    condition     = can(regex("^(mon|tue|wed|thu|fri|sat|sun) ([01][0-9]|2[0-3]):[0-5][0-9]$", var.mysql_maintenance_window_start))
    error_message = "mysql_maintenance_window_start must look like 'sun 05:00': a lower-case three-letter day and a 24-hour UTC time."
  }
}
