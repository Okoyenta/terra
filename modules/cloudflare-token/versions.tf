terraform {
  required_version = ">= 1.12"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = ">= 5.30"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.14"
    }
    oci = {
      source  = "oracle/oci"
      version = ">= 9.0"
    }
  }
}
