variable "name" {
  type        = string
  description = "Bucket name: one of terraform-state, terraform-state-bootstrap, terraform-state-uat (data-model.md State store.name)."

  validation {
    condition     = contains(["terraform-state", "terraform-state-bootstrap", "terraform-state-uat"], var.name)
    error_message = "name must be one of the three state stores defined in data-model.md."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the `terraform` compartment that holds the state stores."
}

variable "namespace" {
  type        = string
  description = "Object Storage namespace of the tenancy."
}

variable "alarm_topic_id" {
  type        = string
  description = "OCID of the notification topic the storage alarm sends to."
}

variable "alarm_threshold_bytes" {
  type        = number
  description = "Stored bytes above which the storage alarm fires (state is a few KB; default 1 GiB)."
  default     = 1073741824

  validation {
    condition     = var.alarm_threshold_bytes > 0 && var.alarm_threshold_bytes <= 10737418240
    error_message = "alarm_threshold_bytes must be between 1 byte and 10 GiB (half the free 20 GB)."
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
