# Cloudflare zones and records under code (spec 002 US2). One domain_<name>.tf per zone holds its
# values; add a zone there and in local.domains.
locals {
  domains = {
    "appliedintelligent.com" = local.domain_appliedintelligent_com
  }

  # Domains whose registration is not verified, each a recorded exception (plan.md):
  # E3 appliedintelligent.com is registered at Spaceship, so Cloudflare Registrar cannot read it.
  registration_exceptions = ["appliedintelligent.com"]
}

module "dns" {
  source   = "../../modules/dns"
  for_each = local.domains

  account_id = var.cloudflare_account_id
  zone_name  = each.key
  zone_type  = each.value.zone_type
  settings   = each.value.settings
  # The extra `id` attribute (used by imports.tf) is dropped by the module's object type.
  records = each.value.records
  # A live record deliberately left out of code; each needs a plan.md Complexity Tracking row.
  unmanaged_record_exceptions = try(each.value.unmanaged_record_exceptions, [])
  # Hostnames another stack routes to its tunnels (spec 004 R6); only tunnel CNAMEs are accepted there.
  records_owned_elsewhere = try(each.value.records_owned_elsewhere, {})
}

module "domains" {
  source = "../../modules/domains"

  account_id              = var.cloudflare_account_id
  domains                 = { for n, d in local.domains : n => { registration = d.registration } }
  registration_exceptions = local.registration_exceptions
  cloudflare_read_token   = var.cloudflare_read_token
}
