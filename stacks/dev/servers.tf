# The dev servers list (constitution V; spec 010 FR-002, research R8): the only place the dev server
# is resized. One entry, `dev`, for the owner's coding tools and agents. Everything per server
# derives from it: the instance, its tunnel and hostnames, its Access applications, its alarms and
# its tags. The caps keep dev inside the free allowance next to prod and a uat run (spec 010 cost:
# 0 USD; data-model.md Servers list).

# The list has its own file on purpose (constitution V); tflint expects variables in variables.tf.
# tflint-ignore: terraform_standard_module_structure
variable "servers" {
  type = map(object({
    ocpus     = number
    memory_gb = number
    boot_gb   = number
    subnet    = string
    # Hostname label => local service and who may reach it. The server also gets ssh-<role>
    # (people and CI) without listing it here.
    routes = optional(map(object({
      service = string
      access  = string
    })), {})
  }))
  description = "The dev server keyed by role (data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet, .routes)."

  default = {
    dev = {
      ocpus     = 1
      memory_gb = 6
      boot_gb   = 50
      subnet    = "dev"
      routes = {
        # The two coding web interfaces, both installed by pons's dev role and for the owner only.
        # Their ports are agreed with pons (docs/pons/dev-role.md; spec 010 research R5); changing
        # one is a linked pons change.
        "code"   = { service = "http://localhost:3773", access = "people" } # T3 Code
        "vscode" = { service = "http://localhost:8080", access = "people" } # VS Code (code-server)
      }
    }
  }

  # --- One server, keyed dev (one dev tunnel, server-dev-tunnel-token) ---------------------------

  validation {
    condition     = length(var.servers) == 1 && contains(keys(var.servers), "dev")
    error_message = "servers must hold exactly one entry, keyed dev (spec 010 FR-002)."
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
    condition     = alltrue([for s in values(var.servers) : s.subnet == "dev"])
    error_message = "subnet must be dev (the one dev subnet); check: ${join(", ", [for k, s in var.servers : k if s.subnet != "dev"])}."
  }

  # The coding interface is for people only: a CI token must never open it (spec 010 FR-006).
  validation {
    condition     = alltrue(flatten([for s in values(var.servers) : [for r in values(s.routes) : r.access == "people"]]))
    error_message = "Every dev route must be people-only; ssh-<role> is the only route CI may use (spec 010 FR-006)."
  }

  validation {
    condition     = alltrue(flatten([for s in values(var.servers) : [for label in keys(s.routes) : !startswith(label, "ssh-")]]))
    error_message = "Do not list ssh-* labels in routes; the stack adds ssh-<role> itself (people and CI)."
  }

  # --- Cost cap: prod (2, 12, 150) + dev + a uat run (1, 6, 50) stay inside 4 cores, 24 GB and,
  # with dev's disk, prod + dev inside 200 GB (spec 010 research R8, clarification Q2) -----------

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.ocpus])) <= 1 && sum(concat([0], [for s in values(var.servers) : s.memory_gb])) <= 6
    error_message = "dev is capped at 1 core and 6 GB, which keeps it free next to prod and a uat run; a larger dev needs a spec change."
  }

  validation {
    condition     = sum(concat([0], [for s in values(var.servers) : s.boot_gb])) <= 50
    error_message = "dev is capped at 50 GB of disk, which keeps prod + dev inside the free 200 GB; a larger dev needs a spec change."
  }
}
