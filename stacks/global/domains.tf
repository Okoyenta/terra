# Cloudflare zones and records under code (spec 002 US2). Each domain is one entry in
# stacks/domains.yaml (spec 017); a domain_<name>.tf holds only what an entry cannot: the names other
# stacks own there, and appliedintelligent.com's records.
module "site_domains" {
  source = "../../modules/site-domains"

  domains = yamldecode(file("${path.module}/${var.domains_file}"))
}

locals {
  domain_details = {
    "appliedintelligent.com" = local.domain_appliedintelligent_com
  }

  domains = {
    for d, e in module.site_domains.domains : d => {
      zone_id   = e.zone_id
      zone_type = "full"
      # The same for every domain (spec 017 FR-007).
      settings = {
        always_use_https = "on"
        min_tls_version  = "1.2"
      }
      registration                = e.registration
      records                     = merge(e.records, try(local.domain_details[d].records, {}))
      records_owned_elsewhere     = try(local.domain_details[d].records_owned_elsewhere, {})
      unmanaged_record_exceptions = try(local.domain_details[d].unmanaged_record_exceptions, [])
    }
  }

  # An entry without `registration` is registered elsewhere, so Cloudflare Registrar cannot read it: the
  # recorded exception (spec 002 plan.md E3; appliedintelligent.com is at Spaceship).
  registration_exceptions = [for d, z in local.domains : d if z.registration == null]

  # Records other modules generate (alert mail, alert-mail.tf; the products' web apps, products.tf),
  # by zone. They are not adopted, so they have no id and stay out of local.domains, which imports.tf
  # reads. Both are in appliedintelligent.com.
  generated_records = {
    (local.alert_mail_zone) = merge(module.alert_mail.dns_records, local.web_app_records)
  }

  # The zone's fixed list, plus what prod routes to the app tunnel: the domain's wildcard and, if routed,
  # its apex (spec 017 FR-006), and each product's two API names (spec 016 FR-005, research R4).
  zone_owned_elsewhere = {
    for d, z in local.domains : d => merge(
      z.records_owned_elsewhere,
      { for n in module.site_domains.accepted_names[d] : n => "prod" },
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
  unmanaged_record_exceptions = each.value.unmanaged_record_exceptions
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
