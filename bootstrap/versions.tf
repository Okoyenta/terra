terraform {
  # Keep in step with .terraform-version; the native oci backend needs at least 1.12.
  required_version = "~> 1.15.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
    # Used only inside modules, but the root pins every provider's minor version (constitution).
    # tflint-ignore: terraform_unused_required_providers
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
  }
}
