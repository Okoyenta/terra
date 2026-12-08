terraform {
  required_version = ">= 1.12"

  required_providers {
    # Cloudflare v5 is a rewrite: check the registry docs, not v4 examples (CLAUDE.md).
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = ">= 5.30"
    }
    oci = {
      source  = "oracle/oci"
      version = ">= 9.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7"
    }
  }
}
