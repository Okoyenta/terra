variable "name" {
  type        = string
  description = "Token name: everyday, global-plan, bootstrap-plan, r2-backup-prod, r2-backup-staging or pages-deploy (data-model.md Cloudflare token.name)."

  validation {
    condition     = contains(["everyday", "global-plan", "bootstrap-plan", "r2-backup-prod", "r2-backup-staging", "pages-deploy"], var.name)
    error_message = "name must be one of the tokens defined in data-model.md."
  }
}

variable "account_id" {
  type        = string
  description = "Cloudflare account id; tokens are account-owned, not tied to a person (data-model.md Cloudflare token.owner)."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "policies" {
  type = list(object({
    permission_groups = list(string)
    resources         = optional(map(string), {})
    all_zones         = optional(bool, false)
  }))
  description = "Allow-policies: permission group names (looked up by name) and the resources they apply to (data-model.md Cloudflare token.policies). Set `all_zones = true` instead of `resources` for every zone of the account: Cloudflare only accepts that nested under the account."

  validation {
    condition     = length(var.policies) > 0 && alltrue([for p in var.policies : length(p.permission_groups) > 0 && (length(p.resources) > 0) != p.all_zones])
    error_message = "Every policy needs at least one permission group and either resources or all_zones, not both."
  }

  validation {
    condition     = alltrue([for p in var.policies : !contains(values(p.resources), "") && !contains(keys(p.resources), "com.cloudflare.api.user.*")])
    error_message = "Resources must be explicit; user-wide scopes are not allowed."
  }
}

variable "permission_group_ids" {
  type        = map(string)
  description = "Optional map of permission group name to id. Leave null to look the ids up by name (normal use); set it to pin ids."
  default     = null
}

variable "vault_secret" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
    secret_name    = string
    endpoint       = string
    bucket         = string
  })
  description = "When set, write the token as R2 S3 credentials into this vault secret (contracts/vault-secrets.md; data-model.md Cloudflare token.delivery)."
  default     = null

  validation {
    condition     = var.vault_secret == null || can(regex("^pons-[a-z0-9-]+$", var.vault_secret.secret_name))
    error_message = "Secrets written for pons must be named pons-*."
  }
}

variable "rotation_days" {
  type        = number
  description = "Days after which the token is replaced in the next reviewed plan (data-model.md Cloudflare token.rotation)."
  default     = 365

  validation {
    condition     = var.rotation_days >= 30 && var.rotation_days <= 365
    error_message = "rotation_days must be between 30 and 365 (yearly at most)."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags for the vault secret; must include `env` and `stack`."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
