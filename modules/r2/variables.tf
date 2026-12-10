variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the stores."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "stores" {
  type = map(object({
    name              = string
    expire_days       = number
    lock_days         = optional(number)
    abort_upload_days = optional(number, 7)
  }))
  description = "Backup stores keyed by the app environment they serve (data-model.md Backup store.key, .name, .expire_days, .lock_days, .abort_upload_days)."

  validation {
    condition     = length(var.stores) >= 1 && alltrue([for k in keys(var.stores) : contains(["prod", "staging"], k)])
    error_message = "stores needs at least one entry, each keyed prod or staging (data-model.md Backup store.key)."
  }

  validation {
    condition = alltrue([
      for k, s in var.stores : can(regex("^ai-[a-z0-9-]+-(prod|staging)$", s.name)) && length(s.name) >= 3 && length(s.name) <= 63 && endswith(s.name, "-${k}")
    ])
    error_message = "Each store name must match ai-<purpose>-<prod|staging>, be 3-63 characters and end in its own key; check: ${join(", ", [for k, s in var.stores : k if !(can(regex("^ai-[a-z0-9-]+-(prod|staging)$", s.name)) && endswith(s.name, "-${k}"))])}."
  }

  validation {
    condition     = length(distinct([for s in values(var.stores) : s.name])) == length(var.stores)
    error_message = "Store names must be unique."
  }

  validation {
    condition     = alltrue([for s in values(var.stores) : s.expire_days == floor(s.expire_days) && s.expire_days >= 1 && s.expire_days <= 365])
    error_message = "expire_days must be a whole number from 1 to 365; check: ${join(", ", [for k, s in var.stores : k if !(s.expire_days == floor(s.expire_days) && s.expire_days >= 1 && s.expire_days <= 365)])}."
  }

  # The lock must not outlast the expiry, or objects stay past it and storage grows (research R2).
  validation {
    condition     = alltrue([for s in values(var.stores) : s.lock_days == null ? true : (s.lock_days == floor(s.lock_days) && s.lock_days >= 1 && s.lock_days <= s.expire_days)])
    error_message = "lock_days must be null or a whole number from 1 to the store's expire_days; check: ${join(", ", [for k, s in var.stores : k if !(s.lock_days == null ? true : (s.lock_days == floor(s.lock_days) && s.lock_days >= 1 && s.lock_days <= s.expire_days))])}."
  }

  validation {
    condition     = alltrue([for s in values(var.stores) : s.abort_upload_days == floor(s.abort_upload_days) && s.abort_upload_days >= 1 && s.abort_upload_days <= 30])
    error_message = "abort_upload_days must be a whole number from 1 to 30; check: ${join(", ", [for k, s in var.stores : k if !(s.abort_upload_days == floor(s.abort_upload_days) && s.abort_upload_days >= 1 && s.abort_upload_days <= 30)])}."
  }
}

variable "location" {
  type        = string
  description = "Location hint for new stores; honoured only when a bucket name is first created (research R1)."
  default     = "weur"

  validation {
    condition     = contains(["apac", "eeur", "enam", "weur", "wnam", "oc"], var.location)
    error_message = "location must be one of apac, eeur, enam, weur, wnam, oc."
  }
}
