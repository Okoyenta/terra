variable "domains" {
  # `any`, not an object type: an object type with optional attributes silently drops a misspelt
  # attribute (retird), so the attribute names are checked by the validations below instead.
  type        = any
  description = "The decoded stacks/domains.yaml: domain => { zone_id, apex, retired, records, registration } (data-model.md Domain entry.zone_id, .apex, .retired, .records, .registration). Only zone_id is required."

  validation {
    condition     = can(keys(var.domains)) && try(length(keys(var.domains)) > 0, false)
    error_message = "domains must be a map of domain => entry with at least one domain."
  }

  validation {
    condition     = try(alltrue([for d in keys(var.domains) : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", d))]), false)
    error_message = "Each domain must be a lower-case name such as example.com; check: ${try(join(", ", [for d in keys(var.domains) : d if !can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", d))]), "the list")}."
  }

  validation {
    condition = try(alltrue([
      for v in values(var.domains) : alltrue([for a in keys(v) : contains(["zone_id", "apex", "retired", "records", "registration"], a)])
    ]), false)
    error_message = "An entry takes only zone_id, apex, retired, records and registration (a misspelt one would be ignored); check: ${try(join(", ", [for d, v in var.domains : d if !try(alltrue([for a in keys(v) : contains(["zone_id", "apex", "retired", "records", "registration"], a)]), false)]), "the list")}."
  }

  # jsonencode shows the YAML type: an unquoted id of digits alone is a number and has lost digits.
  validation {
    condition     = try(alltrue([for v in values(var.domains) : can(regex("^\"[0-9a-f]{32}\"$", jsonencode(v.zone_id)))]), false)
    error_message = "zone_id must be the zone's 32 lower-case hex characters, as text (quote it if it is all digits); check: ${try(join(", ", [for d, v in var.domains : d if !can(regex("^\"[0-9a-f]{32}\"$", jsonencode(v.zone_id)))]), "the list")}."
  }

  validation {
    condition     = try(length(distinct([for v in values(var.domains) : v.zone_id])) == length(keys(var.domains)), false)
    error_message = "Two domains have the same zone_id; check: ${try(join(", ", [for d, v in var.domains : d if length([for w in values(var.domains) : w if w.zone_id == v.zone_id]) > 1]), "the list")}."
  }

  validation {
    condition = try(alltrue([
      for v in values(var.domains) : alltrue([for b in [try(v.apex, false), try(v.retired, false)] : contains(["true", "false"], jsonencode(b))])
    ]), false)
    error_message = "apex and retired must be true or false, unquoted; check: ${try(join(", ", [for d, v in var.domains : d if !alltrue([for b in [try(v.apex, false), try(v.retired, false)] : contains(["true", "false"], jsonencode(b))])]), "the list")}."
  }

  validation {
    condition = try(alltrue([
      for v in values(var.domains) : try(v.registration, null) == null ? true :
      join(",", sort(keys(v.registration))) == "auto_renew,locked,privacy_mode"
    ]), false)
    error_message = "registration takes exactly auto_renew, locked and privacy_mode; leave it out for a domain registered elsewhere; check: ${try(join(", ", [for d, v in var.domains : d if try(v.registration, null) == null ? false : !try(join(",", sort(keys(v.registration))) == "auto_renew,locked,privacy_mode", false)]), "the list")}."
  }

  validation {
    condition = try(alltrue(flatten([
      for v in values(var.domains) : [for r in values(try(v.records, {})) : concat(
        [can(regex("^[0-9a-f]{32}$", r.id)), can(r.name), can(r.type), can(r.ttl)],
        [for a in keys(r) : contains(["id", "name", "type", "content", "data", "ttl", "proxied", "priority", "comment", "tags"], a)],
      )]
    ])), false)
    error_message = "Each record to adopt needs id (32 hex characters), name, type and ttl, and takes otherwise only content, data, proxied, priority, comment and tags (see modules/dns)."
  }

  validation {
    condition = try(alltrue(flatten([
      for d, v in var.domains : [for r in values(try(v.records, {})) : !(try(v.apex, false) && r.name == d && contains(["A", "AAAA", "CNAME"], r.type))]
    ])), false)
    error_message = "apex: true needs the domain itself free of A, AAAA and CNAME records; remove the record first; check: ${try(join(", ", distinct(flatten([for d, v in var.domains : [for r in values(try(v.records, {})) : d if try(v.apex, false) && r.name == d && contains(["A", "AAAA", "CNAME"], r.type)]]))), "the list")}."
  }
}
