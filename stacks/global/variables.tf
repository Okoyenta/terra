variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy (the root compartment); the budget covers all of it."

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

variable "alert_email" {
  type        = string
  description = "Address that receives the budget alerts (spec 002 FR-002, FR-003)."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}
