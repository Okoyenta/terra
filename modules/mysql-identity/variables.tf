variable "env" {
  type        = string
  description = "Environment whose MySQL DB systems this policy covers. Only prod has one (constitution IV)."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "tenancy_ocid" {
  type        = string
  description = "Tenancy OCID; the policy lives at tenancy level, like the server identities."

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_ocid))
    error_message = "tenancy_ocid must be a tenancy OCID."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the environment's compartment: only DB systems in it match the policy."

  validation {
    condition     = can(regex("^ocid1\\.compartment\\.", var.compartment_id))
    error_message = "compartment_id must be a compartment OCID."
  }
}

variable "compartment_path" {
  type        = string
  description = "Policy path of the environment's compartment, where its network and DB systems live, for example ai:prod."

  validation {
    condition     = can(regex("^ai:(prod|uat|dev)$", var.compartment_path))
    error_message = "compartment_path must be ai:prod, ai:uat or ai:dev."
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
