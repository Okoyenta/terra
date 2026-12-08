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
    # Tunnel secrets (spec 004 research R4) and the MySQL admin password (spec 006 research R7).
    # Used only inside modules/tunnel and modules/mysql; pinned here so the root decides the version.
    # tflint-ignore: terraform_unused_required_providers
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    # Outside uptime monitors (spec 004 research R12).
    betteruptime = {
      source  = "BetterStackHQ/better-uptime"
      version = "~> 0.22"
    }
  }
}
