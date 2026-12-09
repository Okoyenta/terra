# Inputs per specs/007-prod-media-storage/contracts/storage-module.md. There is deliberately no
# input for access type, tier, auto-tiering, events or encryption key: they are fixed in the module
# (spec 007 FR-002, FR-003).

variable "env" {
  type        = string
  description = "Environment of the compartment the buckets live in: prod, uat or dev. Names the alarm <env>-media-storage."

  validation {
    condition     = contains(["prod", "uat", "dev"], var.env)
    error_message = "env must be prod, uat or dev."
  }
}

variable "compartment_id" {
  type        = string
  description = "Compartment of the buckets and the alarm; the alarm sums every bucket in it."

  validation {
    condition     = startswith(var.compartment_id, "ocid1.compartment.")
    error_message = "compartment_id must be a compartment OCID."
  }
}

variable "region" {
  type        = string
  description = "Region identifier, for example eu-frankfurt-1, for the S3-compatible endpoint."

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "buckets" {
  type = map(object({
    name                  = string
    serves                = string
    versioning            = bool
    previous_version_days = optional(number)
  }))
  description = "Buckets keyed by a short name. serves is the app environment (prod or staging); previous_version_days, when set, deletes previous versions that many days after they stop being current and needs versioning."

  validation {
    condition     = length(var.buckets) > 0
    error_message = "buckets must hold at least one bucket."
  }

  validation {
    condition = (
      alltrue([for b in values(var.buckets) : can(regex("^ai-[a-z0-9-]+$", b.name))]) &&
      length(distinct([for b in values(var.buckets) : b.name])) == length(var.buckets)
    )
    error_message = "Bucket names must match ^ai-[a-z0-9-]+$ and be unique."
  }

  validation {
    condition     = alltrue([for b in values(var.buckets) : contains(["prod", "staging"], b.serves)])
    error_message = "serves must be prod or staging."
  }

  validation {
    # A conditional, not ||: the right side must not be evaluated when the days are null.
    condition = alltrue([
      for b in values(var.buckets) :
      b.previous_version_days == null ? true : (
        b.versioning && b.previous_version_days >= 1 && b.previous_version_days <= 365 &&
        floor(b.previous_version_days) == b.previous_version_days
      )
    ])
    error_message = "previous_version_days must be null, or a whole number from 1 to 365 on a bucket with versioning = true."
  }
}

variable "abort_multipart_days" {
  type        = number
  description = "Days after which an upload left unfinished is abandoned in every bucket. Its parts count against the free allowance but not in the alarm's metric (spec 007 FR-010a)."
  default     = 7

  validation {
    condition     = var.abort_multipart_days >= 1 && var.abort_multipart_days <= 30 && floor(var.abort_multipart_days) == var.abort_multipart_days
    error_message = "abort_multipart_days must be a whole number from 1 to 30."
  }
}

variable "alarm_topic_id" {
  type        = string
  description = "Notification topic the storage alarm sends to (spec 007 FR-016)."

  validation {
    condition     = startswith(var.alarm_topic_id, "ocid1.onstopic.")
    error_message = "alarm_topic_id must be a notification topic OCID."
  }
}

variable "storage_alarm_gb" {
  type        = number
  description = "Total stored GiB in the compartment at which the warning alarm fires; below the free 20 GiB."
  default     = 15

  validation {
    condition     = var.storage_alarm_gb >= 1 && var.storage_alarm_gb <= 19 && floor(var.storage_alarm_gb) == var.storage_alarm_gb
    error_message = "storage_alarm_gb must be a whole number from 1 to 19, so the warning comes before the free 20 GiB is used."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags; must include `env` and `stack`. `role = media`, `managed_by = terra` and, on buckets, `serves` are added by the module."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack (constitution X)."
  }
}
