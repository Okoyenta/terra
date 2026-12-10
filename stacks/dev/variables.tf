variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy (the root compartment); the dev compartment ai/dev is found under it by name."

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.")
    error_message = "tenancy_ocid must be a tenancy OCID (ocid1.tenancy....)."
  }
}

variable "region" {
  type        = string
  description = "Home region identifier, for example eu-frankfurt-1."

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+-[0-9]+$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "oci_profile" {
  type        = string
  description = "Profile in ~/.oci/config used to authenticate; CI writes the CI profile."
  default     = "DEFAULT"

  validation {
    condition     = length(var.oci_profile) > 0
    error_message = "oci_profile must not be empty."
  }
}

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account that owns the dev tunnel, its Access applications and notifications."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "alert_email" {
  type        = string
  description = "The owner's email: receives dev-alerts, and is the only person Cloudflare Access admits (spec 010 FR-006, FR-015)."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "availability_domain_offset" {
  type        = number
  description = "Moves a new server to the next availability domain. Set only by apply.yml's capacity retry (spec 004 research R7); leave 0 everywhere else."
  default     = 0

  validation {
    condition     = contains([0, 1, 2], var.availability_domain_offset)
    error_message = "availability_domain_offset must be 0, 1 or 2."
  }
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Leave null (normal use): the public keys in stacks/dev/keys/*.pub are used. Tests set it."
  default     = null
}
