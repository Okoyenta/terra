variable "account_id" {
  type        = string
  description = "Cloudflare account whose zones and registrations are checked."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "domains" {
  type = map(object({
    registration = optional(object({
      auto_renew   = bool
      locked       = bool
      privacy_mode = string
    }))
  }))
  description = "Every domain managed in code, keyed by name (data-model.md Domain.name, Domain.registration; Registration.auto_renew, Registration.locked, Registration.privacy_mode). A null registration is only allowed for a domain in registration_exceptions."

  validation {
    condition     = alltrue([for n in keys(var.domains) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", n))])
    error_message = "domains keys must be lower-case domain names."
  }

  validation {
    condition     = alltrue([for d in values(var.domains) : d.registration == null || contains(["off", "redaction"], try(d.registration.privacy_mode, ""))])
    error_message = "registration.privacy_mode must be off or redaction."
  }

  validation {
    condition     = alltrue([for n, d in var.domains : d.registration != null || contains(var.registration_exceptions, n)])
    error_message = "Every domain needs a registration in code unless it is listed in registration_exceptions."
  }
}

variable "registration_exceptions" {
  type        = list(string)
  description = "Domains whose registration is not checked, each a recorded exception in plan.md Complexity Tracking (for example E3: registered outside Cloudflare Registrar)."
  default     = []
}

variable "cloudflare_read_token" {
  type        = string
  description = "Read-only Cloudflare token (the global-plan token) used to read registration settings. Never printed."
  sensitive   = true

  validation {
    condition     = length(var.cloudflare_read_token) > 0
    error_message = "cloudflare_read_token must be set (CLOUDFLARE_READ_TOKEN secret)."
  }
}

variable "live_zone_names" {
  type        = list(string)
  description = "Leave null to read the account's live zones (normal use). Tests set it, because Terraform cannot mock the data source's nested list."
  default     = null
}
