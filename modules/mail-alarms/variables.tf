variable "env" {
  type        = string
  description = "Environment name; prefixes each alarm's name."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the compartment that holds the mail sender; its metrics are there, and so are the alarms."
}

variable "alarm_topic_id" {
  type        = string
  description = "Notification topic the alarms go to. It must not depend on the mail service they watch."
}

variable "volume_limit" {
  type        = number
  description = "Emails in 24 hours at which the owner is warned. 96 a day for 31 days is the last value under the 3,000 free emails a month."
  default     = 80

  validation {
    condition     = var.volume_limit == floor(var.volume_limit) && var.volume_limit >= 1 && var.volume_limit <= 96
    error_message = "volume_limit must be a whole number from 1 to 96, so the free allowance cannot run out without a warning."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `role` and `managed_by` are added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
