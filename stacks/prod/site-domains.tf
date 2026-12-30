# Sites on any of our domains (spec 017): one entry per domain in ../domains.yaml, shared with bootstrap
# and global. Every name of a listed domain without its own record reaches Caddy on the app server through
# its tunnel (main.tf), and pons decides there which site answers. The zone id comes from the entry, not
# from global's state, so one pull request can plan a new domain in every root (research R1).

locals {
  site_wildcards = {
    for d, w in module.site_domains.wildcards : d => merge(w, { service = "http://localhost:80" })
  }

  # Domains asked to be routed whose own name is already an exact route of a server.
  apex_route_clashes = sort([
    for d, w in module.site_domains.wildcards : d
    if w.apex && d == local.zone_name && anytrue([for s in values(var.servers) : contains(keys(s.routes), "@")])
  ])
}

module "site_domains" {
  source = "../../modules/site-domains"

  domains = yamldecode(file("${path.module}/${var.domains_file}"))
}
