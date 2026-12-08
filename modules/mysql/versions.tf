terraform {
  required_version = ">= 1.12"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 9.0"
    }
    # The admin password (spec 006 research R7).
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7"
    }
  }
}
