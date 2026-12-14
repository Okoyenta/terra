variable "compartment_id" {
  type        = string
  description = "OCID of the compartment that holds the sending domain and the sender."
}

variable "zone_name" {
  type        = string
  description = "The DNS zone the sending domain is inside, for example example.com."

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.zone_name))
    error_message = "zone_name must be a lower-case domain name such as example.com."
  }
}

variable "domain" {
  type        = string
  description = "The sending domain: a subdomain of zone_name used for nothing else, because the zone itself may have mail and an SPF record of its own."

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain)) && endswith(var.domain, ".${var.zone_name}")
    error_message = "domain must be a lower-case subdomain of zone_name, never the zone itself."
  }
}

variable "sender" {
  type        = string
  description = "The one approved sender address, on the sending domain. Mail from any other address is refused."

  validation {
    condition     = can(regex("^[a-z0-9._-]+@[^@]+$", var.sender)) && endswith(var.sender, "@${var.domain}")
    error_message = "sender must be a lower-case address on the sending domain."
  }
}

variable "dkim_selector" {
  type        = string
  description = "Name of the signing key, for example terra-202612. A new key needs a new name."

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.dkim_selector))
    error_message = "dkim_selector must be 1-63 lower-case letters, digits and dashes."
  }
}

variable "spf_include" {
  type        = string
  description = "Oracle's SPF include for the region's continent (Email Delivery docs, Configuring SPF)."
  default     = "eu.rp.oracleemaildelivery.com"

  validation {
    condition     = endswith(var.spf_include, "rp.oracleemaildelivery.com")
    error_message = "spf_include must be one of Oracle's commercial includes, ending in rp.oracleemaildelivery.com."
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
