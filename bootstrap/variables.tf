variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy (the root compartment)."

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_ocid))
    error_message = "tenancy_ocid must be a tenancy OCID."
  }
}

variable "region" {
  type        = string
  description = "Home region identifier, for example eu-frankfurt-1. Chosen once, before the first run; it cannot change."

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "oci_profile" {
  type        = string
  description = "Profile in ~/.oci/config used to authenticate: the owner's profile on the first run, the CI profile afterwards."
  default     = "DEFAULT"

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.oci_profile))
    error_message = "oci_profile must be a profile name."
  }
}

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account id that owns the issued tokens."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "cloudflare_account_id must be a 32-character hex id."
  }
}

variable "domains_file" {
  type        = string
  description = "The domains list, relative to this root (spec 017 research R1): the everyday token manages its zones (DNS, zone settings). Tests point it at a fixture; CI never sets it."
  default     = "../stacks/domains.yaml"

  validation {
    condition     = endswith(var.domains_file, ".yaml")
    error_message = "domains_file must be a .yaml file."
  }
}

variable "everyday_account_permissions" {
  type        = list(string)
  description = "Account-level permission groups for the everyday token; extended by PR as each brief needs more."
  default = [
    "Cloudflare Tunnel Write",
    "Access: Apps and Policies Write",
    "Access: Service Tokens Write",
    "Workers R2 Storage Write",
    "Pages Write",
    # Tunnel-down and Access service-token expiry alerts (spec 004 R11, R13).
    "Notifications Write",
  ]

  validation {
    condition     = !anytrue([for p in var.everyday_account_permissions : startswith(p, "Registrar")])
    error_message = "The everyday token must not hold Registrar rights; registration settings are verified with the read-only global-plan token (spec 002 FR-019, research.md R1)."
  }
}

variable "everyday_zone_permissions" {
  type        = list(string)
  description = "Zone-level permission groups for the everyday token, applied to every zone in the domains list."
  default = [
    "DNS Write",
    "Zone Settings Write",
    "Zone Write",
  ]
}

variable "global_plan_account_permissions" {
  type        = list(string)
  description = "Account-level permission groups for the read-only global-plan token (spec 002 FR-020). Read groups only. The prod groups let every everyday plan refresh tunnels, Access and notifications; none reveals a tunnel credential (spec 004 R4, R13)."
  default = [
    "Registrar Domains Read",
    "Cloudflare Tunnel Read",
    "Access: Apps and Policies Read",
    "Access: Service Tokens Read",
    "Notifications Read",
    # R2 and Pages refresh in global plans and the R2 usage check (spec 008 research R4, R5).
    "Workers R2 Storage Read",
    "Pages Read",
  ]

  validation {
    condition     = length(var.global_plan_account_permissions) > 0 && alltrue([for p in var.global_plan_account_permissions : endswith(p, " Read")])
    error_message = "The global-plan token is read-only: every permission group must end in \" Read\"."
  }
}

variable "global_plan_zone_permissions" {
  type        = list(string)
  description = "Zone-level permission groups for the read-only global-plan token, applied to every zone in the account."
  default = [
    "Zone Read",
    "DNS Read",
    "Zone Settings Read",
  ]

  validation {
    condition     = length(var.global_plan_zone_permissions) > 0 && alltrue([for p in var.global_plan_zone_permissions : endswith(p, " Read")])
    error_message = "The global-plan token is read-only: every permission group must end in \" Read\"."
  }
}

variable "cloudflare_permission_group_ids" {
  type        = map(string)
  description = "Optional map of Cloudflare permission group name to id. Leave null (normal use) to look ids up by name."
  default     = null
}

variable "alert_email" {
  type        = string
  description = "Address that receives bootstrap's alarms (confirm the subscription from the email)."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "alert_mail_sender" {
  type        = string
  description = "The one address alert mail is sent from. Equal to alert_mail_sender in stacks/global/alert-mail.tf, which creates it (scripts/tests/alert-mail.test.sh compares them)."
  default     = "monitoring@alerts.appliedintelligent.com"

  validation {
    condition     = can(regex("^[a-z0-9._-]+@[a-z0-9.-]+$", var.alert_mail_sender))
    error_message = "alert_mail_sender must be a lower-case email address."
  }
}

variable "alert_mail_credentials" {
  type        = list(string)
  description = "Labels of the alert mail credentials, one or two; the last is delivered to pons. CI passes the repository variable ALERT_MAIL_CREDENTIALS (docs/runbook.md#alert-mail-rotate). Never reuse a label."
  default     = ["1"]

  validation {
    condition     = length(var.alert_mail_credentials) >= 1 && length(var.alert_mail_credentials) <= 2
    error_message = "alert_mail_credentials must hold one label, or two during a rotation."
  }
}

variable "registry_publish_tokens" {
  type        = list(string)
  description = "Labels of the registry-publish auth tokens, one or two; the last is written to the registry-publish secret. CI passes the repository variable REGISTRY_PUBLISH_TOKENS (docs/runbook.md#registry-token-rotate). Never reuse a label."
  default     = ["1"]

  validation {
    condition     = length(var.registry_publish_tokens) >= 1 && length(var.registry_publish_tokens) <= 2
    error_message = "registry_publish_tokens must hold one label, or two during a rotation."
  }
}

variable "registry_fetch_tokens" {
  type        = list(string)
  description = "Labels of the registry-fetch auth tokens, one or two; the last is delivered to pons. CI passes the repository variable REGISTRY_FETCH_TOKENS (docs/runbook.md#registry-token-rotate). Never reuse a label."
  default     = ["1"]

  validation {
    condition     = length(var.registry_fetch_tokens) >= 1 && length(var.registry_fetch_tokens) <= 2
    error_message = "registry_fetch_tokens must hold one label, or two during a rotation."
  }
}

variable "pons_secret_names" {
  type        = list(string)
  description = "Secrets in the prod vault that pons may read. Every pons-* secret a brief adds is listed here in the same PR."
  default = [
    "pons-media-prod-s3",
    "pons-media-staging-s3",
    "pons-r2-backup-prod",
    "pons-r2-backup-staging",
    # CI Access service token for SSH through Access (spec 004 FR-015).
    "pons-access-ci",
    # MySQL admin, read by pons to create databases and users (spec 006 FR-015).
    "pons-mysql-admin",
    # Outside heartbeat address, read by pons to configure Alertmanager (spec 009 FR-010).
    "pons-betterstack-heartbeat",
    # Mail credential for production alerts, read by pons to configure Alertmanager (spec 012 FR-008).
    "pons-alert-mail-smtp",
    # Backup heartbeat addresses, read by pons to configure the backup jobs (spec 013 FR-010).
    "pons-betterstack-backup-mysql-prod",
    "pons-betterstack-backup-mysql-staging",
    "pons-betterstack-backup-postgres-prod",
    "pons-betterstack-backup-postgres-staging",
    "pons-betterstack-settings-export",
    "pons-betterstack-restore-drill",
    # Registry login for production servers, read by pons (spec 015 FR-015).
    "pons-registry-fetch",
  ]

  validation {
    condition     = length(var.pons_secret_names) > 0 && alltrue([for n in var.pons_secret_names : can(regex("^pons-[a-z0-9-]+$", n))])
    error_message = "pons may only be granted secrets named pons-*."
  }
}
