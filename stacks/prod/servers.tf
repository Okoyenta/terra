# The prod servers list: the only place a server is added, removed or resized (constitution V; spec
# 004 FR-001). Everything per server derives from an entry: the instance, its security groups, its
# tunnel and hostnames, its Access applications, its alarms and its tags. The validations refuse,
# at plan time, any list that leaves the free allowance (constitution II, FR-003, FR-004).

# The list has its own file on purpose (constitution V); tflint expects variables in variables.tf.
# tflint-ignore: terraform_standard_module_structure
variable "servers" {
  type = map(object({
    ocpus     = number
    memory_gb = number
    boot_gb   = number
    subnet    = string
    db_client = optional(bool, false)
    # Hostname label (@ = the zone apex) => local service and who may reach it. Every server also
    # gets ssh-<role> (people and CI) without listing it here.
    routes = optional(map(object({
      service = string
      access  = string
    })), {})
  }))
  description = "Servers keyed by role (data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet, .db_client, .routes)."

  default = {
    app = {
      ocpus     = 1
      memory_gb = 6
      boot_gb   = 50
      subnet    = "app"
      db_client = true
      routes = {
        "@"       = { service = "http://localhost:80", access = "public" }
        "staging" = { service = "http://localhost:80", access = "public" }
      }
    }
    workers = {
      ocpus     = 1
      memory_gb = 6
      # 50 GB since 2026-12-10 (was 100): app, workers, dev and a uat run at OCI's 50 GB minimum fill
      # the free 200 GB. A disk cannot shrink: the change is applied by replacing the server (runbook
      # server-replace).
      boot_gb   = 50
      subnet    = "data"
      db_client = true
      routes = {
        "grafana" = { service = "http://localhost:3000", access = "people" }
      }
    }
  }

  # --- Per entry (FR-004); each message names the server -----------------------------------------

  validation {
    condition     = length(var.servers) >= 1 && alltrue([for k in keys(var.servers) : can(regex("^[a-z][a-z0-9-]{1,20}$", k))])
    error_message = "servers needs at least one entry, each keyed by a role of 2-21 lower-case letters, digits or hyphens."
  }

  validation {
    condition     = alltrue([for s in values(var.servers) : s.ocpus == floor(s.ocpus) && s.ocpus >= 1 && s.ocpus <= 4])
    error_message = "ocpus must be a whole number from 1 to 4; check: ${join(", ", [for k, s in var.servers : k if !(s.ocpus == floor(s.ocpus) && s.ocpus >= 1 && s.ocpus <= 4)])}."
  }

  validation {
    condition     = alltrue([for s in values(var.servers) : s.memory_gb == floor(s.memory_gb) && s.memory_gb >= s.ocpus && s.memory_gb <= 64 * s.ocpus])
    error_message = "memory_gb must be a whole number from ocpus to 64 x ocpus (the A1.Flex ratio); check: ${join(", ", [for k, s in var.servers : k if !(s.memory_gb == floor(s.memory_gb) && s.memory_gb >= s.ocpus && s.memory_gb <= 64 * s.ocpus)])}."
  }

  validation {
    condition     = alltrue([for s in values(var.servers) : s.boot_gb == floor(s.boot_gb) && s.boot_gb >= 50 && s.boot_gb <= 200])
    error_message = "boot_gb must be a whole number from 50 (OCI's minimum boot volume) to 200; check: ${join(", ", [for k, s in var.servers : k if !(s.boot_gb == floor(s.boot_gb) && s.boot_gb >= 50 && s.boot_gb <= 200)])}."
  }

  validation {
    condition     = alltrue([for s in values(var.servers) : contains(["app", "data"], s.subnet)])
    error_message = "subnet must be app or data; check: ${join(", ", [for k, s in var.servers : k if !contains(["app", "data"], s.subnet)])}."
  }

  # A hostname belongs to one server only, including the automatic ssh-<role> (data-model.md Route).
  validation {
    condition = (
      length(flatten([for k, s in var.servers : concat(keys(s.routes), ["ssh-${k}"])])) ==
      length(distinct(flatten([for k, s in var.servers : concat(keys(s.routes), ["ssh-${k}"])])))
    )
    error_message = "Every hostname label must be unique across servers (ssh-<role> is added to each server automatically)."
  }

  # --- Free allowance totals (constitution II, FR-003). A validation fails the plan; a check would only warn.

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.ocpus])) <= var.free_ocpus
    error_message = "Servers use ${sum(concat([0], [for s in values(var.servers) : s.ocpus]))} cores; the free limit free_ocpus is ${var.free_ocpus}. Raise free_ocpus only after an invoice confirms a larger free allowance."
  }

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.memory_gb])) <= var.free_memory_gb
    error_message = "Servers use ${sum(concat([0], [for s in values(var.servers) : s.memory_gb]))} GB of memory; the free limit free_memory_gb is ${var.free_memory_gb}. Raise free_memory_gb only after an invoice confirms a larger free allowance."
  }

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.boot_gb])) <= var.free_storage_gb
    error_message = "Servers' disks total ${sum(concat([0], [for s in values(var.servers) : s.boot_gb]))} GB; the free limit free_storage_gb is ${var.free_storage_gb}."
  }
}
