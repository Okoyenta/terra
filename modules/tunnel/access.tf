# Cloudflare Access in front of every non-public route (constitution III; spec 004 FR-012). The
# people policy admits the owner's email; people-and-ci routes also admit the CI service token.
# Public routes (the sites) get no application.

locals {
  protected = { for label, r in var.routes : label => r if r.access != "public" }
}

resource "cloudflare_zero_trust_access_application" "this" {
  for_each = local.protected

  account_id       = var.account_id
  name             = "${local.name}-${each.key}"
  type             = "self_hosted"
  session_duration = "24h"

  destinations = [{
    type = "public"
    uri  = local.hostnames[each.key]
  }]

  policies = concat(
    [{ id = var.access_policy_ids.people, precedence = 1 }],
    each.value.access == "people-and-ci" ? [{ id = var.access_policy_ids.ci, precedence = 2 }] : [],
  )
}
