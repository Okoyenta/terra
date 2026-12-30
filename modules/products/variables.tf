variable "products" {
  # `any`, not an object type: an object type with optional attributes silently drops a misspelt
  # attribute (api_helth), so the attribute names are checked by the validations below instead.
  type        = any
  description = "The decoded stacks/products.yaml: product name => {} or { api_health = { path, keyword } } (data-model.md Product entry.key, .api_health.path, .api_health.keyword)."

  validation {
    condition     = can(keys(var.products)) && can(tolist(var.products)) == false
    error_message = "products must be a map of product name => entry, such as { lumen = {} }."
  }

  validation {
    condition = try(alltrue([
      for p in keys(var.products) :
      can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", p)) && length(p) >= 2 && length(p) <= 30 && !endswith(p, "-api") && !endswith(p, "-staging") && !startswith(p, "site-")
    ]), false)
    error_message = "Each product name must be 2-30 lower-case letters, digits and single hyphens, start with a letter, not end in -api or -staging (spec 016 research R3), and not start with site-, kept for hosted static sites (spec 017); check: ${try(join(", ", [for p in keys(var.products) : p if !(can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", p)) && length(p) >= 2 && length(p) <= 30 && !endswith(p, "-api") && !endswith(p, "-staging") && !startswith(p, "site-"))]), "the list")}."
  }

  validation {
    condition = try(alltrue([
      for v in values(var.products) : alltrue([for a in keys(v) : contains(["api_health"], a)])
    ]), false)
    error_message = "Each entry is {} or { api_health = { path, keyword } }; no other attribute (a misspelt one would be ignored)."
  }

  validation {
    condition = try(alltrue([
      for v in values(var.products) : alltrue([for a in keys(try(v.api_health, {})) : contains(["path", "keyword"], a)])
    ]), false)
    error_message = "api_health takes only path and keyword."
  }

  validation {
    condition     = try(alltrue([for v in values(var.products) : startswith(tostring(try(v.api_health.path, "/")), "/")]), false)
    error_message = "api_health.path must start with /."
  }

  validation {
    condition     = try(alltrue([for v in values(var.products) : length(tostring(try(v.api_health.keyword, "x"))) > 0]), false)
    error_message = "api_health.keyword must not be empty."
  }
}

variable "zone_name" {
  type        = string
  description = "The zone every product address is under, such as appliedintelligent.com (one level below it, so Universal SSL covers it; research R3)."

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.zone_name))
    error_message = "zone_name must be a lower-case domain name such as example.com."
  }
}
