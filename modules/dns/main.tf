# One Cloudflare zone with every record and the two managed settings (spec 002 US2).
# Adoption is by import blocks in the calling stack; this module never holds them.

# Deleting a zone deletes all its records; removing a domain is a `removed` block in its own PR
# (research.md R11).
resource "cloudflare_zone" "this" {
  account = { id = var.account_id }
  name    = var.zone_name
  type    = var.zone_type

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "this" {
  for_each = var.records

  zone_id = cloudflare_zone.this.id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  # Passed exactly: null and "" (or [] and null) differ in a plan (research.md R2).
  content  = each.value.content
  data     = each.value.data
  proxied  = each.value.proxied
  priority = each.value.priority
  comment  = each.value.comment
  tags     = each.value.tags
}

resource "cloudflare_zone_setting" "this" {
  for_each = tomap(var.settings)

  zone_id    = cloudflare_zone.this.id
  setting_id = each.key
  value      = each.value
}

locals {
  record_key = { for k, r in var.records : k => "${r.type} ${r.name} ${coalesce(r.content, jsonencode(r.data))}" }
  known_keys = toset(concat(values(local.record_key), var.unmanaged_record_exceptions))

  live_results = var.live_record_keys != null ? [] : data.cloudflare_dns_records.live[0].result
  live_keys = var.live_record_keys != null ? var.live_record_keys : [
    for r in local.live_results : "${r.type} ${r.name} ${coalesce(r.content, jsonencode(r.data))}"
  ]
  # A live key is "<type> <name> <content>"; type and name never contain spaces, content may.
  live_parts = [for k in local.live_keys : regex("^(\\S+) (\\S+) (.*)$", k)]
  owned_elsewhere_keys = [
    for p in local.live_parts : join(" ", p)
    if contains(keys(var.records_owned_elsewhere), p[1]) && p[0] == "CNAME" && can(regex("^[0-9a-f-]{36}\\.cfargotunnel\\.com$", p[2]))
  ]
  unmanaged_keys = sort(setsubtract(local.live_keys, setunion(local.known_keys, local.owned_elsewhere_keys)))
}

# Live records for the unmanaged-record guard (FR-010, research.md R5). The guard itself is the
# precondition on output record_ids: it fails every plan, apply and drift check until a record
# made by hand is adopted or excepted. Not a check block (it only warns) and not a terraform_data
# resource (that would add an object to every plan, including the zero-change adoption).
data "cloudflare_dns_records" "live" {
  count = var.live_record_keys == null ? 1 : 0

  zone_id   = cloudflare_zone.this.id
  max_items = var.max_live_records
}
