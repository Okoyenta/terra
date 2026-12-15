variable "name" {
  type        = string
  description = "What sends the signals, in lower-case words (for example `prod alertmanager`). Part of the heartbeat's name (spec 009 data-model.md Heartbeat.name)."

  validation {
    condition     = can(regex("^[a-z0-9]+( [a-z0-9-]+)*$", var.name))
    error_message = "name must be lower-case words, such as \"prod alertmanager\"."
  }
}

variable "period_seconds" {
  type        = number
  description = "How often a signal is expected, in seconds (spec 009 FR-002)."
  default     = 60

  validation {
    condition     = var.period_seconds >= 30 && floor(var.period_seconds) == var.period_seconds
    error_message = "period_seconds must be a whole number of at least 30 (Better Stack's minimum)."
  }
}

variable "alert_after_seconds" {
  type        = number
  description = "Seconds of silence since the last signal before the owner is alerted: the period plus the grace (spec 009 FR-002, research R1)."
  default     = 300

  validation {
    condition     = floor(var.alert_after_seconds) == var.alert_after_seconds && var.alert_after_seconds > var.period_seconds
    error_message = "alert_after_seconds must be a whole number of seconds, more than period_seconds (the grace is the difference)."
  }

  # Better Stack takes period and grace "at least 30 / 0 and less than a year" each (spec 013 research R1).
  validation {
    condition     = var.alert_after_seconds < 31536000
    error_message = "alert_after_seconds must be under a year (31536000 s): Better Stack takes period and grace under a year."
  }
}

variable "enabled" {
  type        = bool
  description = "Whether the heartbeat alerts. False (paused) until the monitoring system sends signals (spec 009 FR-004). Changing it changes only `paused`, in place (FR-005)."
}

variable "severity" {
  type        = string
  description = "Severity named in the heartbeat (constitution X)."
  default     = "CRITICAL"

  validation {
    condition     = contains(["CRITICAL", "WARNING"], var.severity)
    error_message = "severity must be CRITICAL or WARNING."
  }
}

variable "runbook_entry" {
  type        = string
  description = "docs/runbook.md entry named in the heartbeat."
  default     = "monitoring-silent"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]+$", var.runbook_entry))
    error_message = "runbook_entry must be a runbook anchor such as monitoring-silent."
  }
}

variable "secret_name" {
  type        = string
  description = "Name of the vault secret that carries the heartbeat's address to pons (spec 009 FR-008)."

  validation {
    condition     = can(regex("^pons-[a-z0-9-]+$", var.secret_name))
    error_message = "secret_name must be pons-*: the address is for pons, never for servers."
  }
}

variable "vault" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
  })
  description = "Where the address is stored for pons: the environment's compartment, vault and key."

  validation {
    condition = (
      startswith(var.vault.compartment_id, "ocid1.compartment.") &&
      startswith(var.vault.vault_id, "ocid1.vault.") &&
      startswith(var.vault.key_id, "ocid1.key.")
    )
    error_message = "vault needs a compartment, vault and key OCID."
  }
}

variable "tags" {
  type        = map(string)
  description = "Must include `env`, `role` and `stack`; `managed_by = terra` is added. Carried on the secret and, as the tag marker, in the heartbeat's name."

  validation {
    condition     = alltrue([for k in ["env", "role", "stack"] : contains(keys(var.tags), k)])
    error_message = "tags must include env, role and stack (constitution X)."
  }
}
