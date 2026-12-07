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
}

module "domains" {
  source = "../../modules/domains"

  account_id              = var.cloudflare_account_id
  domains                 = { for n, d in local.domains : n => { registration = d.registration } }
  registration_exceptions = local.registration_exceptions
  cloudflare_read_token   = var.cloudflare_read_token
}
