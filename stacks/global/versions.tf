terraform {
  # Keep in step with .terraform-version; the native oci backend needs at least 1.12.
  required_version = "~> 1.15.0"

  # PR 2 holds only the budget, so only the OCI provider is pinned here. The Cloudflare and http
  # providers (spec 002 research.md R1) arrive with the domain adoption in PR 3, so this stack never
  # configures a provider whose credentials are not yet in place.
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
  }
}
