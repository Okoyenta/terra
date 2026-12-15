variable "hostnames" {
  type = map(object({
    role          = string
    path          = optional(string, "/")
    keyword       = optional(string)
    runbook_entry = optional(string, "site-down")
  }))
  description = "Public hostname => role of the server that serves it, and optionally the page to check (path), the text it must contain (keyword) and the runbook entry its alert names (data-model.md Site monitor; spec 014 research R4). Without a keyword the monitor expects a success status from https://<hostname><path>."

  validation {
    condition     = alltrue([for h in keys(var.hostnames) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", h))])
    error_message = "hostnames keys must be lower-case hostnames, not URLs."
  }

  validation {
    condition     = alltrue([for h in values(var.hostnames) : startswith(h.path, "/")])
    error_message = "Each path must start with /; check: ${join(", ", [for k, h in var.hostnames : k if !startswith(h.path, "/")])}."
  }

  validation {
    condition     = alltrue([for h in values(var.hostnames) : h.keyword == null || try(length(h.keyword) > 0, false)])
    error_message = "A keyword, when set, must not be empty."
  }

  validation {
    condition     = alltrue([for h in values(var.hostnames) : can(regex("^[a-z][a-z0-9-]+$", h.runbook_entry))])
    error_message = "Each runbook_entry must be a runbook anchor such as site-down."
  }
}

variable "enabled" {
  type        = map(bool)
  description = "Hostname => true to switch its monitor on. A missing key is off (paused). Each address is switched on by itself once it is served (spec 014 FR-008); a key that is not in hostnames fails the plan."
  default     = {}

  validation {
    condition     = alltrue([for h in keys(var.enabled) : contains(keys(var.hostnames), h)])
    error_message = "enabled names addresses that have no monitor: ${join(", ", [for h in keys(var.enabled) : h if !contains(keys(var.hostnames), h)])}."
  }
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

variable "tags" {
  type        = map(string)
  description = "Must include `env` and `stack`; carried in each monitor's name as the tag marker (plan.md gate 10)."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
