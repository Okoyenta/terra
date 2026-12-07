terraform {
  required_version = "~> 1.15.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = ">= 5.30"
    }
    http = {
      source  = "hashicorp/http"
      version = ">= 3.5"
    }
  }
}
