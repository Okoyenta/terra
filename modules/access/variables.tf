variable "env" {
  type        = string
  description = "Environment: prod, uat or dev. Names are <env>-people and <env>-ci."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the policies and the service token."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "owner_email" {
  type        = string
  description = "The owner's email: the only person Access admits, and where the token-expiry alert goes."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.owner_email))
    error_message = "owner_email must be a valid email address."
  }
}

variable "service_token_duration" {
  type        = string
  description = "Lifetime of the CI service token (data-model.md Access, service token: 8760h, one year)."
  default     = "8760h"

  validation {
    condition     = can(regex("^[0-9]+h$", var.service_token_duration))
    error_message = "service_token_duration must be a number of hours, for example 8760h."
  }
}

variable "vault" {
  type = object({
    compartment_id = string
    vault_id       = string
    key_id         = string
  })
  description = "Where the CI token's credentials are stored for pons: the environment's compartment, vault and key."

  validation {
    condition = (
      startswith(var.vault.compartment_id, "ocid1.compartment.") &&
      startswith(var.vault.vault_id, "ocid1.vault.") &&
      startswith(var.vault.key_id, "ocid1.key.")
    )
    error_message = "vault needs a compartment, vault and key OCID."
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
