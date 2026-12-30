# The domains list (spec 017). No resources and no providers: this module only checks
# stacks/domains.yaml and derives what bootstrap, global and prod each need from it, so all three agree
# (research R1). Per domain: global adopts the zone, bootstrap lets the everyday token manage it, and
# prod routes *.<domain> (and <domain> itself, if asked) to the web proxy on app.

locals {
  domains = {
    for d, v in var.domains : d => {
      zone_id      = v.zone_id
      apex         = try(v.apex, false)
      retired      = try(v.retired, false)
      records      = try(v.records, {})
      registration = try(v.registration, null)
    }
  }
}
