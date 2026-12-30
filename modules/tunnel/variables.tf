variable "env" {
  type        = string
  description = "Environment: prod, uat or dev."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "role" {
  type        = string
  description = "Role of the server this tunnel belongs to (data-model.md Servers list.key)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.role))
    error_message = "role must be 2-21 lower-case letters, digits or hyphens, starting with a letter."
  }
}

variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the tunnel and the Access applications."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "zone_id" {
  type        = string
  description = "Cloudflare zone id the hostnames are created in (from global's zone_ids)."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.zone_id))
    error_message = "zone_id must be a 32-character hex Cloudflare zone id."
  }
}

variable "zone_name" {
  type        = string
  description = "The zone's domain name; route labels are joined to it."

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.zone_name))
    error_message = "zone_name must be a lower-case domain name such as example.com."
  }
}

variable "routes" {
  type = map(object({
    service = string
    access  = string
  }))
  description = "Hostname label (or @ for the zone apex) => local service on this server and who may reach it (data-model.md Route.key (label), Route.service, Route.access)."

  validation {
    condition     = length(var.routes) > 0
    error_message = "routes must hold at least one route."
  }

  validation {
    condition     = alltrue([for k in keys(var.routes) : k == "@" || can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", k))])
    error_message = "Each route label must be @ (the apex) or a lower-case DNS label."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : can(regex("^(http|https|ssh|tcp)://localhost:[0-9]+$", r.service))])
    error_message = "Each route's service must be http, https, ssh or tcp on localhost: a route never points off the server."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : contains(["public", "people", "people-and-ci"], r.access)])
    error_message = "Each route's access must be public, people or people-and-ci."
  }
}

variable "wildcards" {
  type = map(object({
    zone_id = string
    apex    = bool
    service = string
  }))
  description = "Domain => zone id, whether to route the domain itself, and the local service: every name under it without its own record comes here, public (spec 017 data-model.md Tunnel wildcard). Kept apart from routes so its rules always follow the exact ones."
  default     = {}

  validation {
    condition     = alltrue([for d in keys(var.wildcards) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", d))])
    error_message = "Each wildcards key must be a lower-case domain such as example.com, without the *."
  }

  validation {
    condition     = alltrue([for w in values(var.wildcards) : can(regex("^[0-9a-f]{32}$", w.zone_id))])
    error_message = "Each wildcard's zone_id must be a 32-character hex Cloudflare zone id."
  }

  validation {
    condition     = alltrue([for w in values(var.wildcards) : can(regex("^(http|https)://localhost:[0-9]+$", w.service))])
    error_message = "Each wildcard's service must be http or https on localhost: a route never points off the server."
  }
}

variable "access_policy_ids" {
  type = object({
    people = string
    ci     = string
  })
  description = "Ids of the reusable Access policies: people (the owner's email) and ci (the CI service token), from modules/access."

  validation {
    condition     = length(var.access_policy_ids.people) > 0 && length(var.access_policy_ids.ci) > 0
    error_message = "access_policy_ids.people and .ci must not be empty."
  }
}

variable "vault" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
  })
  description = "Where the tunnel token is stored: the environment's compartment, vault and master key."

  validation {
    condition = (
      startswith(var.vault.compartment_id, "ocid1.compartment.") &&
      startswith(var.vault.vault_id, "ocid1.vault.") &&
      startswith(var.vault.key_id, "ocid1.key.")
    )
    error_message = "vault needs a compartment, vault and key OCID."
  }
}

variable "alert_email" {
  type        = string
  description = "Address that receives the tunnel-down alert."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags for the vault secret; must include `env` and `stack`. Cloudflare objects carry them as a marker string (plan.md gate 10)."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}

variable "alert_on_down" {
  type        = bool
  description = "Whether the tunnel-down alert is on. True for every server's own tunnel; false only for a tunnel that is disconnected by design between uses, such as the permanent uat tunnel (spec 005 FR-013, research R11)."
  default     = true
}
