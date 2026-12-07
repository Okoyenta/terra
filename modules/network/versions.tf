terraform {
  # Cross-variable validation (research R6) needs Terraform 1.9 or later; the repo pins 1.15.
  required_version = ">= 1.12"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 9.0"
    }
  }
}
