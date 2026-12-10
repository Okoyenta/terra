terraform {
  required_version = ">= 1.12"

  required_providers {
    betteruptime = {
      source  = "BetterStackHQ/better-uptime"
      version = ">= 0.22"
    }
    oci = {
      source  = "oracle/oci"
      version = ">= 9.15"
    }
  }
}
