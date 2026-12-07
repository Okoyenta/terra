# Inputs of the network module (spec 003 FR-001, FR-010; data-model.md "Module inputs").
# Every range is checked here so a bad value fails the plan with a message naming the input
# (research R6). Checks are split into separate validation blocks, each wrapped in try(), so a
# malformed value reports the shape problem instead of an evaluation error.

variable "env" {
  type        = string
  description = "Environment name (prod, uat, dev); used in display names and as the VCN DNS label (data-model.md Network.dns_label)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,14}$", var.env))
    error_message = "env must start with a lowercase letter and hold at most 15 lowercase letters and digits."
  }
}

variable "compartment_id" {
  type        = string
  description = "OCID of the environment's compartment (ai/<env>), looked up by the stack (data-model.md Network.compartment)."

  validation {
    condition     = startswith(var.compartment_id, "ocid1.compartment.")
    error_message = "compartment_id must be a compartment OCID (ocid1.compartment....)."
  }
}

variable "cidr" {
  type        = string
  description = "IPv4 range of the network, canonical, private, /16 to /24 (data-model.md Network.cidr). prod 10.10.0.0/16, uat 10.20.0.0/16, dev 10.30.0.0/16."

  validation {
    condition = can(regex(
      "^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])/([0-9]|[12][0-9]|3[0-2])$",
      var.cidr
    ))
    error_message = "cidr must be an IPv4 CIDR block such as 10.10.0.0/16."
  }

  validation {
    condition     = try(cidrsubnet(var.cidr, 0, 0) == var.cidr, false)
    error_message = "cidr must be canonical: the address must be the first of its block (10.10.0.0/16, not 10.10.1.5/16)."
  }

  validation {
    condition     = try(tonumber(split("/", var.cidr)[1]) >= 16 && tonumber(split("/", var.cidr)[1]) <= 24, false)
    error_message = "cidr prefix must be between /16 and /24."
  }

  # With a prefix of /16 or longer, membership of the private ranges is decided by the first two
  # octets: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16.
  validation {
    condition = try(
      tonumber(split(".", var.cidr)[0]) == 10 ||
      (tonumber(split(".", var.cidr)[0]) == 172 && tonumber(split(".", var.cidr)[1]) >= 16 && tonumber(split(".", var.cidr)[1]) <= 31) ||
      (tonumber(split(".", var.cidr)[0]) == 192 && tonumber(split(".", var.cidr)[1]) == 168),
      false
    )
    error_message = "cidr must be inside a private range: 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16."
  }
}

variable "subnets" {
  type = map(object({
    cidr = string
  }))
  description = "Private subnets by name (for example app, data). The name is also the DNS label. Each range is canonical, /24 to /28, inside cidr, and overlaps no other (data-model.md Subnet.cidr, Subnet.dns_label)."

  validation {
    condition     = length(var.subnets) >= 1
    error_message = "subnets must hold at least one subnet."
  }

  validation {
    condition     = alltrue([for name in keys(var.subnets) : can(regex("^[a-z][a-z0-9]{0,14}$", name))])
    error_message = "subnets keys must start with a lowercase letter and hold at most 15 lowercase letters and digits."
  }

  validation {
    condition = alltrue([for s in values(var.subnets) : can(regex(
      "^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])/([0-9]|[12][0-9]|3[0-2])$",
      s.cidr
    )) && try(cidrsubnet(s.cidr, 0, 0) == s.cidr, false)])
    error_message = "subnets cidr values must be canonical IPv4 CIDR blocks such as 10.10.1.0/24."
  }

  validation {
    condition     = alltrue([for s in values(var.subnets) : try(tonumber(split("/", s.cidr)[1]) >= 24 && tonumber(split("/", s.cidr)[1]) <= 28, false)])
    error_message = "subnets cidr prefixes must be between /24 and /28."
  }

  # Inside the network: the subnet's address, masked to the network's prefix, is the network.
  validation {
    condition = alltrue([for s in values(var.subnets) : try(
      tonumber(split("/", s.cidr)[1]) >= tonumber(split("/", var.cidr)[1]) &&
      "${cidrhost("${split("/", s.cidr)[0]}/${split("/", var.cidr)[1]}", 0)}/${split("/", var.cidr)[1]}" == var.cidr,
      false
    )])
    error_message = "subnets cidr values must lie inside the network cidr."
  }

  # Two aligned blocks overlap exactly when one contains the other: masked to the shorter prefix,
  # their addresses are equal.
  validation {
    condition = alltrue(flatten([
      for i, sa in values(var.subnets) : [
        for j, sb in values(var.subnets) : j <= i || try(
          cidrhost("${split("/", sa.cidr)[0]}/${min(tonumber(split("/", sa.cidr)[1]), tonumber(split("/", sb.cidr)[1]))}", 0) !=
          cidrhost("${split("/", sb.cidr)[0]}/${min(tonumber(split("/", sa.cidr)[1]), tonumber(split("/", sb.cidr)[1]))}", 0),
          false
        )
      ]
    ]))
    error_message = "subnets must not overlap each other."
  }
}

variable "bastion_subnet_key" {
  type        = string
  description = "Name of the subnet the bastion's private endpoint sits in (data-model.md Bastion.target subnet)."
  default     = "app"

  validation {
    condition     = contains(keys(var.subnets), var.bastion_subnet_key)
    error_message = "bastion_subnet_key must be one of the keys of subnets."
  }
}

variable "bastion_client_cidrs" {
  type        = list(string)
  description = "Addresses allowed to open a bastion session (data-model.md Bastion.client_cidr_block_allow_list). Closed by default with a documentation address (192.0.2.1/32); widened to the owner's /32 by PR only during an incident (runbook bastion-break-glass)."

  validation {
    condition     = length(var.bastion_client_cidrs) >= 1 && length(var.bastion_client_cidrs) <= 20
    error_message = "bastion_client_cidrs must hold between 1 and 20 entries."
  }

  validation {
    condition = alltrue([for c in var.bastion_client_cidrs : can(regex(
      "^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])/([0-9]|[12][0-9]|3[0-2])$",
      c
    )) && try(cidrsubnet(c, 0, 0) == c, false)])
    error_message = "bastion_client_cidrs entries must be canonical IPv4 CIDR blocks such as 203.0.113.7/32."
  }

  validation {
    condition     = alltrue([for c in var.bastion_client_cidrs : try(tonumber(split("/", c)[1]) >= 24, false)])
    error_message = "bastion_client_cidrs entries must be /24 or narrower; the internet (0.0.0.0/0) is never allowed."
  }
}

variable "tags" {
  type        = map(string)
  description = "Freeform tags for every resource; must include env and stack. managed_by = terra is added by the module (constitution X)."

  validation {
    condition     = contains(keys(var.tags), "env") && contains(keys(var.tags), "stack")
    error_message = "tags must include env and stack."
  }
}
