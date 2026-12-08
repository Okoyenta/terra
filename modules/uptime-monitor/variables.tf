variable "hostnames" {
  type        = map(string)
  description = "Public hostname => role of the server that serves it (data-model.md Site monitor). Each gets one monitor of https://<hostname>/."

  validation {
    condition     = alltrue([for h in keys(var.hostnames) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", h))])
    error_message = "hostnames keys must be lower-case hostnames, not URLs."
  }
}

variable "enabled" {
  type        = bool
  description = "Whether the monitors run. False (paused) until the sites are served; the pons brief that serves them sets it (spec 004 FR-022)."
}

variable "severity" {
  type        = string
  description = "Severity named in each monitor (constitution X)."
  default     = "CRITICAL"

  validation {
    condition     = contains(["CRITICAL", "WARNING"], var.severity)
    error_message = "severity must be CRITICAL or WARNING."
  }
}

variable "runbook_entry" {
  type        = string
  description = "docs/runbook.md entry named in each monitor."
  default     = "site-down"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]+$", var.runbook_entry))
    error_message = "runbook_entry must be a runbook anchor such as site-down."
  }
}

variable "tags" {
  type        = map(string)
  description = "Must include `env` and `stack`; carried in each monitor's name as the tag marker (plan.md gate 10)."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
