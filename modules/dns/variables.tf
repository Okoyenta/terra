variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the zone."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "zone_name" {
  type        = string
  description = "The zone's domain name, lower case (data-model.md Domain.name)."

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.zone_name))
    error_message = "zone_name must be a lower-case domain name such as example.com."
  }
}

variable "zone_type" {
  type        = string
  description = "Cloudflare zone type as it is today (data-model.md Domain.zone_type)."
  default     = "full"

  validation {
    condition     = contains(["full", "partial", "secondary"], var.zone_type)
    error_message = "zone_type must be full, partial or secondary."
  }
}

variable "settings" {
  type = object({
    always_use_https = string
    min_tls_version  = string
  })
  description = "The two zone settings terra manages (data-model.md Domain.settings.always_use_https, Domain.settings.min_tls_version). No other setting is touched."

  validation {
    condition     = contains(["on", "off"], var.settings.always_use_https)
    error_message = "settings.always_use_https must be on or off."
  }

  validation {
    condition     = contains(["1.0", "1.1", "1.2", "1.3"], var.settings.min_tls_version)
    error_message = "settings.min_tls_version must be 1.0, 1.1, 1.2 or 1.3."
  }
}

variable "records" {
  type = map(object({
    name     = string
    type     = string
    content  = optional(string)
    data     = optional(any)
    ttl      = number
    proxied  = optional(bool)
    priority = optional(number)
    comment  = optional(string)
    tags     = optional(set(string), [])
  }))
  description = "Every record of the zone, keyed by a readable stable key, values exactly as live (data-model.md Domain.records, Record.*). Names are fully qualified."

  validation {
    condition     = alltrue([for r in values(var.records) : r.ttl == 1 || (r.ttl >= 30 && r.ttl <= 86400)])
    error_message = "Record ttl must be 1 (automatic) or between 30 and 86400 (data-model.md Record.ttl)."
  }

  validation {
    condition     = alltrue([for r in values(var.records) : !contains(["MX", "SRV", "URI"], r.type) || r.priority != null])
    error_message = "MX, SRV and URI records need a priority (data-model.md Record.priority)."
  }

  validation {
    condition     = alltrue([for r in values(var.records) : (r.content == null) != (r.data == null)])
    error_message = "Each record sets exactly one of content or data."
  }
}

variable "unmanaged_record_exceptions" {
  type        = list(string)
  description = "Live records deliberately left out of code, as keys \"<type> <name> <content>\" (data-model.md Domain.unmanaged_record_exceptions). Each needs a row in plan.md Complexity Tracking."
  default     = []
}

variable "max_live_records" {
  type        = number
  description = "Upper bound on records read for the unmanaged-record guard; keep it above the zone's record count."
  default     = 1000
}

variable "live_record_keys" {
  type        = list(string)
  description = "Leave null to read the zone's live records (normal use). Tests set it to the live keys \"<type> <name> <content>\", because Terraform cannot mock the data source's nested list."
  default     = null
}

variable "records_owned_elsewhere" {
  type        = map(string)
  description = "Fully qualified names routed to a tunnel created outside this module (name => the environment whose tunnel serves it), for example the tunnel hostnames of prod (spec 004 R6) and ssh-uat (spec 005 R12). The unmanaged-record guard accepts a live record at such a name only when it is a CNAME to <uuid>.cfargotunnel.com; anything else there still fails."
  default     = {}

  validation {
    condition     = alltrue([for s in values(var.records_owned_elsewhere) : contains(["prod", "uat", "dev"], s)])
    error_message = "records_owned_elsewhere values must be prod, uat or dev (the environment whose tunnel serves the name)."
  }

  validation {
    condition = alltrue([
      for n in keys(var.records_owned_elsewhere) :
      n == lower(n) && (n == var.zone_name || endswith(n, ".${var.zone_name}"))
    ])
    error_message = "records_owned_elsewhere keys must be lower-case names inside zone_name."
  }
}
