# Adoption of the live zones, records and the two managed settings (spec 002 research.md R2, R3).
# These stay after the apply: once in state they are no-ops, and they record where each object
# came from.
locals {
  import_records = merge([
    for d, z in local.domains : {
      for k, r in z.records : "${d}/${k}" => { domain = d, key = k, id = "${z.zone_id}/${r.id}" }
    }
  ]...)

  import_settings = merge([
    for d, z in local.domains : {
      for s in keys(z.settings) : "${d}/${s}" => { domain = d, setting = s, id = "${z.zone_id}/${s}" }
    }
  ]...)
}

import {
  for_each = local.domains
  to       = module.dns[each.key].cloudflare_zone.this
  id       = each.value.zone_id
}

import {
  for_each = local.import_records
  to       = module.dns[each.value.domain].cloudflare_dns_record.this[each.value.key]
  id       = each.value.id
}

import {
  for_each = local.import_settings
  to       = module.dns[each.value.domain].cloudflare_zone_setting.this[each.value.setting]
  id       = each.value.id
}
