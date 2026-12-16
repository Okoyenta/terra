# Contract: specs/016-product-addresses/contracts/stacks.md, data-model.md "Derived names".

output "web_apps" {
  description = "Pages project name => { hostname }: <p> and <p>-staging per product (global's modules/pages sites)."
  value = merge({}, [
    for p, n in local.names : {
      (p)            = { hostname = n.web_production }
      "${p}-staging" = { hostname = n.web_staging }
    }
  ]...)
}

output "api_routes" {
  description = "Tunnel route label => { service, access }: <p>-api and <p>-api-staging, public, to Caddy on localhost:80 (prod's app tunnel)."
  value = merge({}, [
    for p in keys(local.names) : {
      "${p}-api"         = { service = "http://localhost:80", access = "public" }
      "${p}-api-staging" = { service = "http://localhost:80", access = "public" }
    }
  ]...)
}

output "api_hostnames" {
  description = "Every API hostname, sorted: accepted by global as prod's (records_owned_elsewhere)."
  value       = sort(flatten([for n in values(local.names) : [n.api_production, n.api_staging]]))
}

output "api_monitors" {
  description = "Production API hostname => { path, keyword, runbook_entry }: the outside health check of each product (spec 016 FR-007). Staging and web app addresses get none (FR-017)."
  value = {
    for p, n in local.names : n.api_production => {
      path          = local.products[p].path
      keyword       = local.products[p].keyword
      runbook_entry = "api-down"
    }
  }
}

output "labels" {
  description = "Every derived label (four per product), for the stacks' clash checks."
  value       = local.labels

  precondition {
    condition     = length(local.labels) == length(distinct(local.labels))
    error_message = "Two products derive the same label: ${join(", ", [for l in distinct(local.labels) : l if length([for x in local.labels : x if x == l]) > 1])}."
  }
}

output "products" {
  description = "Product => { web = { production, staging }, api = { production, staging }, project = { production, staging }, monitor = { url, keyword } }: hostnames and project names for the stacks' handover outputs."
  value = {
    for p, n in local.names : p => {
      web     = { production = n.web_production, staging = n.web_staging }
      api     = { production = n.api_production, staging = n.api_staging }
      project = { production = p, staging = "${p}-staging" }
      monitor = { url = "https://${n.api_production}${local.products[p].path}", keyword = local.products[p].keyword }
    }
  }
}
