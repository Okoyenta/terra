variable "env" {
  type        = string
  description = "Environment whose media buckets the lifecycle service may act on. Only prod has them today."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "tenancy_ocid" {
  type        = string
  description = "Tenancy OCID; the policy lives at tenancy level, like the other service policies."

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.")
    error_message = "tenancy_ocid must be a tenancy OCID."
  }
}

variable "region" {
  type        = string
  description = "Home region identifier, for example eu-frankfurt-1; names the service principal objectstorage-<region>."

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "compartment_path" {
  type        = string
  description = "Policy path of the environment's compartment, where its buckets live, for example ai:prod."

  validation {
    condition     = can(regex("^ai:(prod|uat|dev)$", var.compartment_path))
    error_message = "compartment_path must be ai:prod, ai:uat or ai:dev."
  }
}

variable "bucket_names" {
  type        = list(string)
  description = "Buckets with lifecycle rules; the service may act on these only (spec 007 FR-011)."

  validation {
    condition     = length(var.bucket_names) > 0 && alltrue([for b in var.bucket_names : can(regex("^ai-[a-z0-9-]+$", b))])
    error_message = "bucket_names must hold at least one name matching ^ai-[a-z0-9-]+$."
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
