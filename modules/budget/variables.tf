variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy; the budget lives in and targets the whole tenancy (data-model.md Budget.target)."

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.")
    error_message = "tenancy_ocid must be a tenancy OCID (ocid1.tenancy....)."
  }
}

variable "name" {
  type        = string
  description = "Budget display name, for example tenancy-monthly."

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name must be lowercase letters, digits and hyphens."
  }
}

variable "amount_usd" {
  type        = number
  description = "Monthly budget amount in USD (data-model.md Budget.amount_usd)."

  validation {
    condition     = var.amount_usd > 0
    error_message = "amount_usd must be greater than 0."
  }
}

variable "alert_email" {
  type        = string
  description = "Address that receives every budget alert (data-model.md Alert.recipients). Budget alerts need no subscription."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "alerts" {
  type = map(object({
    type           = string
    threshold_type = string
    threshold      = number
    severity       = string
    runbook        = string
  }))
  description = "Exactly four alerts keyed by a short name (data-model.md Budget.alerts; Alert.type, Alert.threshold_type, Alert.threshold, Alert.severity, Alert.runbook)."

  validation {
    condition     = length(var.alerts) == 4
    error_message = "The budget has exactly four alerts: 1 USD actual, 50% actual, 100% actual, 100% forecast (spec 002 FR-002)."
  }

  validation {
    condition = alltrue([for a in values(var.alerts) : (
      contains(["ACTUAL", "FORECAST"], a.type) &&
      contains(["ABSOLUTE", "PERCENTAGE"], a.threshold_type) &&
      a.threshold > 0 &&
      contains(["WARNING", "CRITICAL"], a.severity) &&
      can(regex("^[a-z0-9-]+$", a.runbook))
    )])
    error_message = "Each alert needs type ACTUAL|FORECAST, threshold_type ABSOLUTE|PERCENTAGE, threshold > 0, severity WARNING|CRITICAL and a runbook anchor."
  }

  validation {
    condition     = length(distinct([for a in values(var.alerts) : "${a.type}/${a.threshold_type}/${a.threshold}"])) == length(var.alerts)
    error_message = "Alerts must be unique by type, threshold type and threshold."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module (data-model.md Budget.tags)."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
