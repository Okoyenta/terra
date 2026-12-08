terraform {
  # Keep in step with .terraform-version; the native oci backend needs at least 1.12.
  required_version = "~> 1.15.0"

  # OCI and time only: a uat run holds no Cloudflare or other credential (spec 005 FR-011;
  # scripts/tests/uat-root.test.sh).
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.15"
    }
    # created_at (spec 005 research R6).
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }
}
