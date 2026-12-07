# Account-wide domain checks (spec 002 US2). Writes nothing: Cloudflare provider v5 has no
# registrar resource, so registration settings are verified, not managed (plan.md exception E1).

locals {
  checked = {
    for n, d in var.domains : n => d.registration
    if !contains(var.registration_exceptions, n)
  }
}

# Live zones for the unmanaged-zone guard (FR-010, research.md R5); the guard is the precondition
# on output domain_names.
data "cloudflare_zones" "live" {
  count = var.live_zone_names == null ? 1 : 0

  account   = { id = var.account_id }
  max_items = 1000
}

locals {
  live_zone_names = var.live_zone_names != null ? var.live_zone_names : [for z in data.cloudflare_zones.live[0].result : z.name]
  unmanaged_zones = sort(setsubtract(local.live_zone_names, keys(var.domains)))
}

# Registration settings from Cloudflare Registrar (research.md R1). The token is only in the
# request header; no error message refers to it.
data "http" "registration" {
  for_each = local.checked

  url = "https://api.cloudflare.com/client/v4/accounts/${var.account_id}/registrar/registrations/${each.key}"
  request_headers = {
    Authorization = "Bearer ${var.cloudflare_read_token}"
    Accept        = "application/json"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && try(jsondecode(self.response_body).success, false)
      error_message = "Registrar lookup for ${each.key} failed (HTTP ${self.status_code}); see docs/runbook.md#registrar-change."
    }

    postcondition {
      condition     = try(jsondecode(self.response_body).result.status, "") == "active"
      error_message = "Registration of ${each.key}: status is not active; see docs/runbook.md#registrar-change."
    }

    postcondition {
      condition     = try(jsondecode(self.response_body).result.auto_renew, null) == each.value.auto_renew
      error_message = "Registration of ${each.key}: auto_renew differs from code; see docs/runbook.md#registrar-change."
    }

    postcondition {
      condition     = try(jsondecode(self.response_body).result.locked, null) == each.value.locked
      error_message = "Registration of ${each.key}: locked differs from code; see docs/runbook.md#registrar-change."
    }

    postcondition {
      condition     = try(jsondecode(self.response_body).result.privacy_mode, null) == each.value.privacy_mode
      error_message = "Registration of ${each.key}: privacy_mode differs from code; see docs/runbook.md#registrar-change."
    }
  }
}
