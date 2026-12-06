variable "name" {
  type        = string
  description = "Compartment name, lowercase letters, digits and hyphens (for example `prod`)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,99}$", var.name))
    error_message = "name must be lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "parent_id" {
  type        = string
  description = "OCID of the parent compartment (the tenancy OCID for a top-level compartment)."

  validation {
    condition     = can(regex("^ocid1\\.(tenancy|compartment)\\.", var.parent_id))
    error_message = "parent_id must be a tenancy or compartment OCID."
  }
}

variable "description" {
  type        = string
  description = "Human-readable description shown in the console."

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must not be empty."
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
