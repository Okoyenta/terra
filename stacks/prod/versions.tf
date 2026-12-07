terraform {
  # Keep in step with .terraform-version; the native oci backend needs at least 1.12.
  required_version = "~> 1.15.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
  }
}
