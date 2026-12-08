# Inputs of the uat stack (spec 005 data-model.md "Inputs set by the workflow"). The uat stack reads
# no other stack's state (FR-007): everything it needs from elsewhere is an input or a lookup by name.

variable "tenancy_ocid" {
  type        = string
  description = "OCID of the tenancy (the root compartment); the uat compartment ai/uat is found under it by name."

  validation {
    condition     = startswith(var.tenancy_ocid, "ocid1.tenancy.")
    error_message = "tenancy_ocid must be a tenancy OCID (ocid1.tenancy....)."
  }
}

variable "region" {
  type        = string
  description = "Home region identifier, for example eu-frankfurt-1."

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+-[0-9]+$", var.region))
    error_message = "region must look like eu-frankfurt-1."
  }
}

variable "oci_profile" {
  type        = string
  description = "Profile in ~/.oci/config used to authenticate; CI writes the uat profile."
  default     = "DEFAULT"

  validation {
    condition     = length(var.oci_profile) > 0
    error_message = "oci_profile must not be empty."
  }
}

variable "run_branch" {
  type        = string
  description = "Branch the uat was created from; set by uat.yml from github.ref_name, shown in the handover and when a second create is refused (FR-002, FR-004)."
  default     = "local"

  validation {
    condition     = length(var.run_branch) > 0 && length(var.run_branch) <= 255
    error_message = "run_branch must be a non-empty branch name of at most 255 characters."
  }
}

variable "run_commit" {
  type        = string
  description = "Commit the uat was created from; set by uat.yml from github.sha. Destroy and the reaper check it out, so a uat is destroyed by the code that made it (research R8)."
  default     = "0000000000000000000000000000000000000000"

  validation {
    condition     = can(regex("^[0-9a-f]{40}$", var.run_commit))
    error_message = "run_commit must be a full 40-character commit SHA."
  }
}

variable "availability_domain_offset" {
  type        = number
  description = "Moves the uat server to the next availability domain. Set only by the capacity retry (spec 004 research R7); leave 0 everywhere else."
  default     = 0

  validation {
    condition     = contains([0, 1, 2], var.availability_domain_offset)
    error_message = "availability_domain_offset must be 0, 1 or 2."
  }
}

variable "ssh_hostname" {
  type        = string
  description = "The SSH hostname of the permanent uat tunnel (global's uat.tf), listed in the handover. An input, because uat reads no other stack's state (FR-007)."
  default     = "ssh-uat.appliedintelligent.com"

  validation {
    condition     = can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", var.ssh_hostname))
    error_message = "ssh_hostname must be a lower-case host name such as ssh-uat.appliedintelligent.com."
  }
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Leave null (normal use): the public keys in stacks/uat/keys/*.pub are used. Tests set it."
  default     = null
}
