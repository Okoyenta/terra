variable "name" {
  type        = string
  description = "Name shared by the user, its group and its policy (data-model.md Identity.name)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,62}$", var.name))
    error_message = "name must be 3-63 lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "description" {
  type        = string
  description = "What this identity is for and who holds its credential."

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must not be empty."
  }
}

variable "email" {
  type        = string
  description = "Contact email for the user. Identity Domains require one even for robot users; use a +tag of the owner's mailbox."

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.email))
    error_message = "email must be a valid email address."
  }
}

variable "tenancy_ocid" {
  type        = string
  description = "Tenancy OCID; users, groups and policies live at tenancy level."

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_ocid))
    error_message = "tenancy_ocid must be a tenancy OCID."
  }
}

variable "api_public_keys" {
  type        = map(string)
  description = "API signing public keys (PEM), keyed by file name (data-model.md Identity.api_public_keys). Private halves never enter Terraform."
  default     = {}

  validation {
    condition     = length(var.api_public_keys) <= 3
    error_message = "OCI allows at most 3 API keys per user; remove the old key before adding a fourth."
  }

  validation {
    condition     = alltrue([for k in values(var.api_public_keys) : startswith(trimspace(k), "-----BEGIN PUBLIC KEY-----")])
    error_message = "api_public_keys must hold PEM public keys only, never private keys."
  }
}

variable "customer_secret_key" {
  type        = bool
  description = "Create one S3-compatible customer secret key for this user (media-storage identities only; data-model.md Identity.customer_secret_key)."
  default     = false
}

variable "rotation_days" {
  type        = number
  description = "Days after which the customer secret key is replaced in the next reviewed plan."
  default     = 365

  validation {
    condition     = var.rotation_days >= 30 && var.rotation_days <= 365
    error_message = "rotation_days must be between 30 and 365 (yearly at most)."
  }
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
  description = "Where to write the customer secret key as a JSON vault secret (contracts/vault-secrets.md). Requires customer_secret_key."
  default     = null

  validation {
    condition     = var.vault_secret == null || var.customer_secret_key
    error_message = "vault_secret needs customer_secret_key = true."
  }

  validation {
    condition     = var.vault_secret == null || can(regex("^pons-[a-z0-9-]+$", var.vault_secret.secret_name))
    error_message = "Secrets written for pons must be named pons-* (contracts/vault-secrets.md)."
  }
}

variable "smtp_credentials" {
  type        = list(string)
  description = "Labels of the mail (SMTP) credentials of this user, at most two; the last one is delivered to smtp_secret. Empty keeps SMTP off. Never reuse a label."
  default     = []

  validation {
    condition     = length(var.smtp_credentials) <= 2
    error_message = "OCI allows at most 2 SMTP credentials per user; remove the old label before adding a third."
  }

  validation {
    condition     = length(distinct(var.smtp_credentials)) == length(var.smtp_credentials) && alltrue([for l in var.smtp_credentials : can(regex("^[a-z0-9-]+$", l))])
    error_message = "Labels must be different from each other and hold lower-case letters, digits and dashes only."
  }
}

variable "smtp_secret" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
    secret_name    = string
    host           = string
    port           = number
    from           = string
  })
  description = "Where to write the delivered mail credential as a JSON vault secret (docs/pons/alert-mail.md). Requires smtp_credentials."
  default     = null

  validation {
    condition     = var.smtp_secret == null || length(var.smtp_credentials) > 0
    error_message = "smtp_secret needs at least one label in smtp_credentials."
  }

  validation {
    condition     = var.smtp_secret == null || can(regex("^pons-[a-z0-9-]+$", var.smtp_secret.secret_name))
    error_message = "Secrets written for pons must be named pons-* (contracts/vault-secrets.md)."
  }
}

variable "auth_tokens" {
  type        = list(string)
  description = "Labels of the auth tokens of this user, at most two; the last one is delivered to auth_token_secret. Empty keeps auth tokens off. Never reuse a label (spec 015 data-model.md Token labels)."
  default     = []

  validation {
    condition     = length(var.auth_tokens) <= 2
    error_message = "OCI allows at most 2 auth tokens per user; remove the old label before adding a third."
  }

  validation {
    condition     = length(distinct(var.auth_tokens)) == length(var.auth_tokens) && alltrue([for l in var.auth_tokens : can(regex("^[a-z0-9-]+$", l))])
    error_message = "Labels must be different from each other and hold lower-case letters, digits and dashes only."
  }
}

variable "auth_token_secret" {
  type = object({
    compartment_id    = string
    vault_id          = string
    key_id            = string
    secret_name       = string
    registry          = string
    username          = string
    repository_prefix = string
  })
  description = "Where to write the delivered auth token as a JSON vault secret with the registry login (spec 015 data-model.md Secrets). Requires auth_tokens."
  default     = null

  validation {
    condition     = var.auth_token_secret == null || length(var.auth_tokens) > 0
    error_message = "auth_token_secret needs at least one label in auth_tokens."
  }

  # Server identities read server-* secrets (spec 006); a token must never be named so they can read it.
  validation {
    condition     = var.auth_token_secret == null || (can(regex("^[a-z][a-z0-9-]+$", var.auth_token_secret.secret_name)) && !startswith(var.auth_token_secret.secret_name, "server-"))
    error_message = "secret_name must be lower-case letters, digits and dashes, and must not start with server- (servers read those)."
  }
}

variable "policy_statements" {
  type        = list(string)
  description = "Policy statements for this identity's group, attached at tenancy level. Use the literal token GROUP for the group name."
  default     = []

  validation {
    condition     = alltrue([for s in var.policy_statements : can(regex("^Allow group GROUP to ", s))])
    error_message = "Each statement must start with 'Allow group GROUP to ' so it can only grant to this identity."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
