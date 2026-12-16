variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the projects and the zone of their domains."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "sites" {
  type = map(object({
    hostname          = string
    production_branch = optional(string, "main")
  }))
  description = "Sites (may be empty) keyed by Pages project name (data-model.md Site.key, Site.hostname, Site.production_branch)."

  validation {
    # May be empty: retiring the last product must reach the allow-destroy guard (spec 016 T046).
    condition     = alltrue([for k in keys(var.sites) : can(regex("^[a-z0-9][a-z0-9-]{0,57}$", k))])
    error_message = "Each site is keyed by a project name of 1-58 lower-case letters, digits or hyphens."
  }

  validation {
    condition     = alltrue([for s in values(var.sites) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", s.hostname))])
    error_message = "Each hostname must be a lower-case hostname, not a URL; check: ${join(", ", [for k, s in var.sites : k if !can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", s.hostname))])}."
  }

  validation {
    condition     = length(distinct([for s in values(var.sites) : s.hostname])) == length(var.sites)
    error_message = "Each hostname belongs to one site only."
  }

  validation {
    condition     = alltrue([for s in values(var.sites) : length(s.production_branch) > 0])
    error_message = "production_branch must not be empty."
  }
}
