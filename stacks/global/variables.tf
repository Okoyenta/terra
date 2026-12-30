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

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account that owns the zones."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be a 32-character hex Cloudflare account id."
  }
}

variable "cloudflare_read_token" {
  type        = string
  description = "Read-only global-plan token, used only to read registration settings (spec 002 research.md R6)."
  sensitive   = true
}

# --- Spec 008: off-cloud backups --------------------------------------------------------------

variable "r2_usage_alert_gb" {
  type        = number
  description = "Total R2 storage, in GB, above which the weekly drift run fails and opens an issue (spec 008 FR-016, research R4). The free tier is 10 GB."
  default     = 8

  validation {
    condition     = var.r2_usage_alert_gb == floor(var.r2_usage_alert_gb) && var.r2_usage_alert_gb >= 1 && var.r2_usage_alert_gb <= 10
    error_message = "r2_usage_alert_gb must be a whole number from 1 to 10."
  }
}

# Tests point it at fixtures (spec 016 research R11); CI never sets it.
variable "domains_file" {
  type        = string
  description = "Path, relative to this stack, of the domains list shared with bootstrap and prod (spec 017 research R1). Leave the default; tests set fixtures."
  default     = "../domains.yaml"

  validation {
    condition     = endswith(var.domains_file, ".yaml")
    error_message = "domains_file must be a .yaml file."
  }
}

variable "products_file" {
  type        = string
  description = "Path, relative to this stack, of the products list shared with prod (spec 016 research R1). Leave the default; tests set fixtures."
  default     = "../products.yaml"

  validation {
    condition     = endswith(var.products_file, ".yaml")
    error_message = "products_file must be a .yaml file."
  }
}
