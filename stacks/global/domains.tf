# Cloudflare zones and records under code (spec 002 US2). One domain_<name>.tf per zone holds its
# values; add a zone there and in local.domains.
locals {
  domains = {
    "appliedintelligent.com" = local.domain_appliedintelligent_com
  }

  # Domains whose registration is not verified, each a recorded exception (plan.md):
  # E3 appliedintelligent.com is registered at Spaceship, so Cloudflare Registrar cannot read it.
  registration_exceptions = ["appliedintelligent.com"]

  # Records other modules generate (alert mail, alert-mail.tf; the products' web apps, products.tf),
  # by zone. They are not adopted, so they have no id and stay out of local.domains, which imports.tf
  # reads. Both are in appliedintelligent.com.
  generated_records = {
    (local.alert_mail_zone) = merge(module.alert_mail.dns_records, local.web_app_records)
  }

  # The zone's fixed list plus each product's two API names, which prod routes to the app tunnel
  # (spec 016 FR-005, research R4).
  zone_owned_elsewhere = {
    for d, z in local.domains : d => merge(
      try(z.records_owned_elsewhere, {}),
      d == local.products_zone ? { for h in module.products.api_hostnames : h => "prod" } : {},
    )
  }

  # Adopted records plus the generated ones. A key in both would silently
  # replace a live record; stacks/global/tests checks that none is. No try() here: it would make the
  # whole map unknown while one value is, and for_each needs its keys (tests/first_apply.tftest.hcl).
  zone_records = {
    for d, z in local.domains : d => merge(z.records, [for zone, records in local.generated_records : records if zone == d]...)
  }
}

module "dns" {
  source   = "../../modules/dns"
  for_each = local.domains

  account_id = var.cloudflare_account_id
  zone_name  = each.key
  zone_type  = each.value.zone_type
  settings   = each.value.settings
  # The extra `id` attribute (used by imports.tf) is dropped by the module's object type.
  records = local.zone_records[each.key]
  # A live record deliberately left out of code; each needs a plan.md Complexity Tracking row.
  unmanaged_record_exceptions = try(each.value.unmanaged_record_exceptions, [])
  # Hostnames another stack routes to its tunnels (spec 004 R6); only tunnel CNAMEs are accepted there.
  records_owned_elsewhere = local.zone_owned_elsewhere[each.key]
}

module "domains" {
  source = "../../modules/domains"

  account_id              = var.cloudflare_account_id
  domains                 = { for n, d in local.domains : n => { registration = d.registration } }
  registration_exceptions = local.registration_exceptions
  cloudflare_read_token   = var.cloudflare_read_token
}
