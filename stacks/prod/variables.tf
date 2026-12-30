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

variable "site_monitors_enabled" {
  type        = map(bool)
  description = "Full hostname => true to switch that public address's outside monitor on. Missing = off (paused). Each address is switched on by itself once it serves, in a one-line PR (spec 014 FR-008); a key that is not a monitored address fails the plan. Replaced sites_monitored (spec 004 FR-022)."
  # Both serve pons's holding page since 2026-12-19 (pons spec 002).
  default = {
    "appliedintelligent.com"         = true
    "staging.appliedintelligent.com" = true
  }

  # A misspelt key would otherwise be ignored and leave its monitor silently paused.
  validation {
    condition     = alltrue([for h in keys(var.site_monitors_enabled) : contains(keys(local.site_checks), h)])
    error_message = "site_monitors_enabled names addresses that have no outside monitor: ${join(", ", [for h in keys(var.site_monitors_enabled) : h if !contains(keys(local.site_checks), h)])}. Monitored: ${join(", ", sort(keys(local.site_checks)))}."
  }
}

variable "monitoring_heartbeat_enabled" {
  type        = bool
  description = "Turns the outside heartbeat of prod's monitoring on. False (paused) until pons's Alertmanager sends signals; PR 3 of spec 009 sets it. Changes only the heartbeat's paused state, in place: its address stays the same, so pons needs no change."
  default     = false
}

variable "backup_heartbeats_enabled" {
  type        = map(bool)
  description = "One switch per backup check, by key (mysql_prod, mysql_staging, postgres_prod, postgres_staging, settings_export, restore_drill; spec 013). A key left out is off (paused) until that job sends signals; switching one on changes only that check's paused state, in place: its address stays the same, so pons needs no change."
  default     = {}

  # A map, not an object with optional attributes: Terraform silently drops an unknown attribute, so a
  # misspelt key would switch nothing on and raise no error (spec 013 research R4).
  validation {
    condition = alltrue([
      for k in keys(var.backup_heartbeats_enabled) :
      contains(["mysql_prod", "mysql_staging", "postgres_prod", "postgres_staging", "settings_export", "restore_drill"], k)
    ])
    error_message = "backup_heartbeats_enabled keys must be backup checks: mysql_prod, mysql_staging, postgres_prod, postgres_staging, settings_export, restore_drill."
  }
}

variable "betterstack_free_heartbeats" {
  type        = number
  description = "Heartbeats included in Better Stack's free plan. The plan fails if prod's heartbeats (monitoring plus backups) exceed it (spec 013 FR-015)."
  default     = 10

  validation {
    condition     = var.betterstack_free_heartbeats >= 1 && var.betterstack_free_heartbeats <= 100 && floor(var.betterstack_free_heartbeats) == var.betterstack_free_heartbeats
    error_message = "betterstack_free_heartbeats must be a whole number from 1 to 100."
  }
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

# --- Spec 016: products ---------------------------------------------------------------------------

# Tests point it at fixtures (spec 016 research R11); CI never sets it.
variable "domains_file" {
  type        = string
  description = "Path, relative to this stack, of the domains list shared with bootstrap and global (spec 017 research R1). Leave the default; tests set fixtures."
  default     = "../domains.yaml"

  validation {
    condition     = endswith(var.domains_file, ".yaml")
    error_message = "domains_file must be a .yaml file."
  }
}

variable "products_file" {
  type        = string
  description = "Path, relative to this stack, of the products list shared with global (spec 016 research R1). Leave the default; tests set fixtures."
  default     = "../products.yaml"

  validation {
    condition     = endswith(var.products_file, ".yaml")
    error_message = "products_file must be a .yaml file."
  }
}

variable "betterstack_free_monitors" {
  type        = number
  description = "Monitors included in Better Stack's free plan (data-model.md Monitor budget.betterstack_free_monitors). The plan fails if prod's site and product monitors plus betterstack_monitors_elsewhere exceed it (spec 016 FR-010, research R8)."
  default     = 10

  validation {
    condition     = var.betterstack_free_monitors >= 1 && var.betterstack_free_monitors <= 100 && floor(var.betterstack_free_monitors) == var.betterstack_free_monitors
    error_message = "betterstack_free_monitors must be a whole number from 1 to 100."
  }
}

variable "betterstack_monitors_elsewhere" {
  type        = number
  description = "Better Stack monitors prod cannot see, counted against the free plan (data-model.md Monitor budget.betterstack_monitors_elsewhere): 3 reserved for the company site and two blogs (spec 008 PR 2b, global)."
  default     = 3

  validation {
    condition     = var.betterstack_monitors_elsewhere >= 0 && floor(var.betterstack_monitors_elsewhere) == var.betterstack_monitors_elsewhere
    error_message = "betterstack_monitors_elsewhere must be a whole number, 0 or more."
  }
}
