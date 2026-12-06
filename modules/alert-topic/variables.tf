variable "name" {
  type        = string
  description = "Topic name, for example bootstrap-alerts."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,62}$", var.name))
    error_message = "name must be 3-63 lowercase letters, digits and hyphens."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the compartment that holds the topic."
}

variable "email" {
  type        = string
  description = "Address that receives the alarms; the subscription must be confirmed from the email."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.email))
    error_message = "email must be a valid email address."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
