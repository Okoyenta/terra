# The uat servers list (constitution V; spec 005 FR-009, research R5). One entry, `uat`: there is one
# permanent uat tunnel, so one uat server. Sizes follow prod's rules; the totals are capped so a uat
# run costs what spec 005 states (data-model.md Servers list).

# The list has its own file on purpose (constitution V); tflint expects variables in variables.tf.
# tflint-ignore: terraform_standard_module_structure
variable "servers" {
  type = map(object({
    ocpus     = number
    memory_gb = number
    boot_gb   = number
    subnet    = string
  }))
  description = "The uat server keyed by role (data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet)."

  default = {
    uat = {
      ocpus     = 1
      memory_gb = 6
      boot_gb   = 50
      subnet    = "uat"
    }
  }

  # --- One server, keyed uat (there is one uat tunnel, server-uat-tunnel-token) ------------------

  validation {
    condition     = length(var.servers) == 1 && contains(keys(var.servers), "uat")
    error_message = "servers must hold exactly one entry, keyed uat: the permanent uat tunnel serves one server."
  }

  # --- Per entry, as prod (each message names the server) ----------------------------------------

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
    condition     = alltrue([for s in values(var.servers) : s.subnet == "uat"])
    error_message = "subnet must be uat (the one uat subnet); check: ${join(", ", [for k, s in var.servers : k if s.subnet != "uat"])}."
  }

  # --- Cost cap: a run costs what spec 005 states (1 core, 6 GB, 50 GB disk) ----------------------
  # 50 GB since 2026-12-10: app, workers, dev and a uat run at 50 GB each fill the free 200 GB.

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.ocpus])) <= 1 && sum(concat([0], [for s in values(var.servers) : s.memory_gb])) <= 6
    error_message = "A uat run is capped at 1 core and 6 GB, the cost spec 005 states; a larger test needs a spec change."
  }

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.boot_gb])) <= 50
    error_message = "A uat run is capped at 50 GB of disk: with app, workers and dev at 50 GB each that fills the free 200 GB; a larger test needs a spec change."
  }
}
