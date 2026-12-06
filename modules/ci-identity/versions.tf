terraform {
  required_version = ">= 1.12"

  required_providers {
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
