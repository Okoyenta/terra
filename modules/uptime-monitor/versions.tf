terraform {
  required_version = ">= 1.12"

  required_providers {
    betteruptime = {
      source  = "BetterStackHQ/better-uptime"
      version = ">= 0.20"
    }
  }
}
