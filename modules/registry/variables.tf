# Inputs per specs/015-app-image-registry/data-model.md. There is deliberately no input for
# visibility or immutability: repositories are always private (spec 015 FR-004), and Oracle does not
# support immutable repositories yet (research R9).

variable "env" {
  type        = string
  description = "Environment of the compartment the repositories live in. Only prod has a registry (spec 015 FR-018)."

  validation {
    condition     = var.env == "prod"
    error_message = "Only prod has an image registry (spec 015 FR-018)."
  }
}

variable "compartment_id" {
  type        = string
  description = "Compartment of the repositories (ai/prod)."

  validation {
    condition     = startswith(var.compartment_id, "ocid1.compartment.")
    error_message = "compartment_id must be a compartment OCID."
  }
}

variable "region" {
  type        = string
  description = "Region identifier, for example eu-frankfurt-1, for the registry host."

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "apps" {
  type = map(object({
    description = string
  }))
  description = "The app list: one private repository fabrica/<key> per entry (data-model.md App list). Adding an app is one entry."

  validation {
    condition     = length(var.apps) >= 1
    error_message = "List at least one app."
  }

  validation {
    condition     = alltrue([for name in keys(var.apps) : can(regex("^[a-z][a-z0-9-]{1,38}[a-z0-9]$", name))])
    error_message = "App names are 3-40 lower-case letters, digits and dashes, starting with a letter and not ending with a dash."
  }

  validation {
    condition     = alltrue([for a in values(var.apps) : length(trimspace(a.description)) > 0])
    error_message = "Every app needs a one-line description."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include env and stack. role = registry, app and managed_by = terra are added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack."
  }
}
