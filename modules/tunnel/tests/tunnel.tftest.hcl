# Tunnel module invariants on a plan with mocked providers (spec 004 FR-008, FR-011, FR-012,
# FR-013, FR-017; contracts/modules.md `modules/tunnel`).

mock_provider "cloudflare" {
  override_during = plan
}

mock_provider "oci" {
  override_during = plan
}

mock_provider "random" {
  override_during = plan
}

override_resource {
  target          = random_bytes.secret
  override_during = plan
  values          = { base64 = "bW9jay10dW5uZWwtc2VjcmV0LW1vY2stdHVubmVsLXNlY3JldA==" }
}

override_resource {
  target          = cloudflare_zero_trust_tunnel_cloudflared.this
  override_during = plan
  values          = { id = "0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f" }
}

override_resource {
  target          = oci_vault_secret.token
  override_during = plan
  values          = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock-app-token" }
}

override_resource {
  target          = cloudflare_zero_trust_access_application.this
  override_during = plan
  values          = { id = "access-app-mock" }
}

variables {
  env        = "prod"
  role       = "app"
  account_id = "0123456789abcdef0123456789abcdef"
  zone_id    = "fedcba9876543210fedcba9876543210"
  zone_name  = "example.com"
  routes = {
    "@"       = { service = "http://localhost:80", access = "public" }
    "staging" = { service = "http://localhost:80", access = "public" }
    "ssh-app" = { service = "ssh://localhost:22", access = "people-and-ci" }
    "grafana" = { service = "http://localhost:3000", access = "people" }
  }
  access_policy_ids = { people = "policy-people-mock", ci = "policy-ci-mock" }
  vault = {
    compartment_id = "ocid1.compartment.oc1..mock-prod"
    vault_id       = "ocid1.vault.oc1.eu-frankfurt-1.mock"
    key_id         = "ocid1.key.oc1.eu-frankfurt-1.mock"
  }
  alert_email = "owner@example.com"
  tags        = { env = "prod", stack = "prod" }
}

# --- US3: one tunnel, token only in the vault ---------------------------------------------------

run "token_only_in_the_vault" {
  command = plan

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared.this.name == "prod-app" && cloudflare_zero_trust_tunnel_cloudflared.this.config_src == "cloudflare"
    error_message = "One remotely managed tunnel per server, named <env>-<role>."
  }

  assert {
    condition     = oci_vault_secret.token.secret_name == "server-app-tunnel-token" && oci_vault_secret.token.vault_id == var.vault.vault_id
    error_message = "The token is stored as server-<role>-tunnel-token in the environment's vault (contracts/vault-secrets.md)."
  }

  assert {
    condition = nonsensitive(
      jsondecode(base64decode(base64decode(oci_vault_secret.token.secret_content[0].content))) == {
        a = "0123456789abcdef0123456789abcdef"
        t = "0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f"
        s = "bW9jay10dW5uZWwtc2VjcmV0LW1vY2stdHVubmVsLXNlY3JldA=="
      }
    )
    error_message = "The vault secret holds the run token built from account, tunnel and secret (research R4)."
  }

  assert {
    condition     = issensitive(oci_vault_secret.token.secret_content[0].content)
    error_message = "The token content must be sensitive, so it never shows in a plan (FR-008)."
  }

  assert {
    condition = !strcontains(
      jsonencode([output.tunnel_id, output.token_secret_id, output.hostnames, output.public_hostnames, output.access_app_ids]),
      "bW9jay10dW5uZWwtc2VjcmV0"
    )
    error_message = "No output may carry the tunnel secret or token (FR-008, FR-025)."
  }
}

run "ingress_and_cnames_follow_the_routes" {
  command = plan

  assert {
    condition = jsonencode([for r in cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress : r.hostname]) == jsonencode([
      "example.com", "grafana.example.com", "ssh-app.example.com", "staging.example.com", null
    ])
    error_message = "Ingress lists every route (sorted), then the catch-all."
  }

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[4].service == "http_status:404"
    error_message = "The last ingress rule is the http_status:404 catch-all."
  }

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[2].service == "ssh://localhost:22"
    error_message = "Each hostname goes to its route's service."
  }

  assert {
    condition = alltrue([
      for r in cloudflare_dns_record.this :
      r.type == "CNAME" && r.content == "0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com" && r.proxied == true && r.ttl == 1
    ])
    error_message = "Every hostname is a proxied CNAME to <tunnel_id>.cfargotunnel.com, ttl automatic (research R6)."
  }

  assert {
    condition     = cloudflare_dns_record.this["@"].name == "example.com" && cloudflare_dns_record.this["ssh-app"].name == "ssh-app.example.com"
    error_message = "@ is the zone apex; other labels are <label>.<zone>."
  }

  assert {
    condition     = alltrue([for r in cloudflare_dns_record.this : r.comment == "managed_by=terra env=prod stack=prod role=app"])
    error_message = "DNS records carry the tag marker in their comment (plan.md gate 10)."
  }

  assert {
    condition     = output.public_hostnames == tolist(["example.com", "staging.example.com"])
    error_message = "public_hostnames lists the routes with access = public."
  }
}

run "rejects_a_route_off_the_server" {
  command = plan
  variables {
    routes = { "ssh-app" = { service = "ssh://10.10.2.5:22", access = "people-and-ci" } }
  }
  expect_failures = [var.routes]
}

run "rejects_a_bad_label" {
  command = plan
  variables {
    routes = { "Bad_Label" = { service = "http://localhost:80", access = "public" } }
  }
  expect_failures = [var.routes]
}

run "rejects_a_bad_access_value" {
  command = plan
  variables {
    routes = { "ssh-app" = { service = "ssh://localhost:22", access = "everyone" } }
  }
  expect_failures = [var.routes]
}

# --- Spec 017: a domain's wildcard and apex, after every exact name (FR-002 to FR-005, research R7) ---

run "no_wildcards_by_default" {
  command = plan

  assert {
    condition     = length(cloudflare_dns_record.wildcard) == 0 && length(cloudflare_dns_record.apex) == 0 && output.wildcard_hostnames == {}
    error_message = "Without wildcards the tunnel holds only its exact routes (uat, dev and workers)."
  }
}

run "wildcards_come_after_every_exact_name" {
  command = plan

  variables {
    routes = {
      "@"       = { service = "http://localhost:80", access = "public" }
      "auth"    = { service = "http://localhost:80", access = "public" }
      "ssh-app" = { service = "ssh://localhost:22", access = "people-and-ci" }
      "zeta"    = { service = "http://localhost:81", access = "public" }
    }
    wildcards = {
      "example.com"    = { zone_id = "fedcba9876543210fedcba9876543210", apex = false, service = "http://localhost:80" }
      "second.example" = { zone_id = "0123456789abcdef0123456789abcdef", apex = true, service = "http://localhost:80" }
    }
  }

  # The tunnel uses the first rule that matches, so this order is what keeps exact names working.
  assert {
    condition = jsonencode([for r in cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress : r.hostname]) == jsonencode([
      "example.com", "auth.example.com", "ssh-app.example.com", "zeta.example.com",
      "second.example",
      "*.example.com", "*.second.example",
      null,
    ])
    error_message = "Ingress order: exact names, routed domains, wildcards, then the catch-all (data-model.md Ingress order)."
  }

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[7].service == "http_status:404"
    error_message = "The catch-all stays last."
  }

  assert {
    condition = (
      toset(keys(cloudflare_dns_record.wildcard)) == toset(["example.com", "second.example"]) &&
      toset(keys(cloudflare_dns_record.apex)) == toset(["second.example"]) &&
      cloudflare_dns_record.wildcard["second.example"].name == "*.second.example" &&
      cloudflare_dns_record.wildcard["second.example"].zone_id == "0123456789abcdef0123456789abcdef" &&
      cloudflare_dns_record.apex["second.example"].name == "second.example" &&
      cloudflare_dns_record.apex["second.example"].zone_id == "0123456789abcdef0123456789abcdef"
    )
    error_message = "Each domain gets its wildcard record in its own zone, and its apex only when asked."
  }

  assert {
    condition = alltrue([
      for r in concat(values(cloudflare_dns_record.wildcard), values(cloudflare_dns_record.apex)) :
      r.type == "CNAME" && r.content == "0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com" && r.proxied == true && r.ttl == 1 &&
      r.comment == "managed_by=terra env=prod stack=prod role=app"
    ])
    error_message = "Wildcard and apex records are proxied CNAMEs to the tunnel, with the tag marker."
  }

  assert {
    condition     = output.public_hostnames == tolist(["auth.example.com", "example.com", "zeta.example.com"]) && toset(keys(output.access_app_ids)) == toset(["ssh-app"])
    error_message = "Wildcards add no outside monitor (public_hostnames) and no Access application (FR-013, FR-014)."
  }

  assert {
    condition     = output.wildcard_hostnames == { "example.com" = ["*.example.com"], "second.example" = ["*.second.example", "second.example"] }
    error_message = "wildcard_hostnames lists what each domain routes here."
  }
}

run "rejects_a_wildcard_as_a_route" {
  command = plan
  variables {
    routes = { "*" = { service = "http://localhost:80", access = "public" } }
  }
  expect_failures = [var.routes]
}

run "rejects_a_wildcard_off_the_server" {
  command = plan
  variables {
    wildcards = { "example.com" = { zone_id = "fedcba9876543210fedcba9876543210", apex = false, service = "http://10.10.1.5:80" } }
  }
  expect_failures = [var.wildcards]
}

run "rejects_a_wildcard_zone_id" {
  command = plan
  variables {
    wildcards = { "example.com" = { zone_id = "nope", apex = false, service = "http://localhost:80" } }
  }
  expect_failures = [var.wildcards]
}

run "rejects_a_wildcard_domain" {
  command = plan
  variables {
    wildcards = { "*.example.com" = { zone_id = "fedcba9876543210fedcba9876543210", apex = false, service = "http://localhost:80" } }
  }
  expect_failures = [var.wildcards]
}

# --- US4: Access in front of every non-public hostname ------------------------------------------

run "access_apps_per_non_public_route" {
  command = plan

  assert {
    condition     = toset(keys(cloudflare_zero_trust_access_application.this)) == toset(["ssh-app", "grafana"])
    error_message = "Only non-public routes get an Access application; public sites get none (FR-012, FR-013)."
  }

  assert {
    condition = (
      [for p in cloudflare_zero_trust_access_application.this["grafana"].policies : p.id] == ["policy-people-mock"] &&
      [for p in cloudflare_zero_trust_access_application.this["ssh-app"].policies : p.id] == ["policy-people-mock", "policy-ci-mock"]
    )
    error_message = "people routes admit only the owner; people-and-ci routes also admit the CI service token."
  }

  assert {
    condition = alltrue([
      for k, a in cloudflare_zero_trust_access_application.this :
      a.type == "self_hosted" && length(a.destinations) == 1 && a.destinations[0].uri == (k == "@" ? "example.com" : "${k}.example.com")
    ])
    error_message = "Each Access app is self-hosted with its hostname as its only destination."
  }

  assert {
    condition     = cloudflare_zero_trust_access_application.this["ssh-app"].name == "prod-app-ssh-app"
    error_message = "Access apps are named <env>-<role>-<label> (tag convention, plan.md gate 10)."
  }
}

# --- US6: tunnel-down alert ---------------------------------------------------------------------

run "tunnel_down_alert" {
  command = plan

  assert {
    condition = (
      cloudflare_notification_policy.down.alert_type == "tunnel_health_event" &&
      cloudflare_notification_policy.down.filters.tunnel_id == tolist(["0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f"])
    )
    error_message = "One tunnel health alert per tunnel, filtered on this tunnel (FR-017)."
  }

  assert {
    condition     = cloudflare_notification_policy.down.enabled == true
    error_message = "The tunnel-down alert is on by default, so prod is unchanged (spec 005 research R11)."
  }

  assert {
    condition = (
      strcontains(cloudflare_notification_policy.down.name, "CRITICAL") &&
      strcontains(cloudflare_notification_policy.down.name, "tunnel-down") &&
      strcontains(cloudflare_notification_policy.down.description, "managed_by=terra env=prod stack=prod role=app")
    )
    error_message = "The alert names its severity and runbook entry, and carries the tag marker (FR-019, plan.md gate 10)."
  }
}

# Spec 005 FR-013, research R11: the permanent uat tunnel is disconnected whenever no uat runs, so
# its down alert exists in code but is switched off.
run "tunnel_down_alert_can_be_switched_off" {
  command = plan

  variables {
    alert_on_down = false
  }

  assert {
    condition     = cloudflare_notification_policy.down.enabled == false
    error_message = "alert_on_down = false must disable the tunnel-down alert (spec 005 FR-013)."
  }
}
