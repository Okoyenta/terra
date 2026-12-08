terraform {
  # Keep in step with .terraform-version; the native oci backend needs at least 1.12.
  required_version = "~> 1.15.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
    # Cloudflare v5 is a rewrite: check the registry docs, not v4 examples (CLAUDE.md).
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
    # Tunnel secrets inside modules/tunnel for the permanent uat tunnel (spec 005 R1); the root pins it.
    # tflint-ignore: terraform_unused_required_providers
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    # Reads registration settings from Cloudflare Registrar (spec 002 research.md R1).
    http = {
      source  = "hashicorp/http"
      version = "~> 3.5"
    }
  }
}
