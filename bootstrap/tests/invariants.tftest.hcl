# Security invariants of bootstrap, checked on a plan with mocked providers (FR-003, FR-022;
# data-model.md Permission rule). A failure here means a credential would reach beyond its scope.

mock_provider "oci" {
  mock_data "oci_objectstorage_namespace" {
    defaults = { namespace = "mockns" }
  }
}

mock_provider "time" {}

mock_provider "cloudflare" {}

variables {
  # Terraform cannot mock the permission-group list (nested list); pin the ids instead.
  cloudflare_permission_group_ids = {
    "Cloudflare Tunnel Write"              = "00000000000000000000000000000001"
    "Access: Apps and Policies Write"      = "00000000000000000000000000000002"
    "Access: Service Tokens Write"         = "00000000000000000000000000000003"
    "Workers R2 Storage Write"             = "00000000000000000000000000000004"
    "Pages Write"                          = "00000000000000000000000000000005"
    "DNS Write"                            = "00000000000000000000000000000006"
    "Zone Settings Write"                  = "00000000000000000000000000000007"
    "Zone Write"                           = "00000000000000000000000000000008"
    "Account API Tokens Read"              = "00000000000000000000000000000009"
    "Workers R2 Storage Bucket Item Write" = "00000000000000000000000000000010"
    "Registrar Domains Read"               = "00000000000000000000000000000011"
    "Zone Read"                            = "00000000000000000000000000000012"
    "DNS Read"                             = "00000000000000000000000000000013"
    "Zone Settings Read"                   = "00000000000000000000000000000014"
    "Notifications Write"                  = "00000000000000000000000000000015"
    "Cloudflare Tunnel Read"               = "00000000000000000000000000000016"
    "Access: Apps and Policies Read"       = "00000000000000000000000000000017"
    "Access: Service Tokens Read"          = "00000000000000000000000000000018"
    "Notifications Read"                   = "00000000000000000000000000000019"
    "Workers R2 Storage Read"              = "00000000000000000000000000000020"
    "Pages Read"                           = "00000000000000000000000000000021"
  }
  tenancy_ocid          = "ocid1.tenancy.oc1..mock"
  region                = "eu-frankfurt-1"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
  domains_file          = "tests/fixtures/domains-two.yaml"
  alert_email           = "owner@example.com"
}

run "no_tenancy_or_ai_wide_all_resources" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements : !can(regex("all-resources in (tenancy|compartment ai)($| )", st))
      ]
    ]))
    error_message = "No identity may hold all-resources in the tenancy or the whole ai tree (FR-022)."
  }
}

run "everyday_has_no_identity_rights_and_no_other_state" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for name in ["terraform-ci", "terraform-ci-plan"] : [
        for st in module.identity[name].policy_statements :
        !can(regex("to (manage|use|read) (users|groups|dynamic-groups|policies|compartments|tag-namespaces|api-keys|identity-family|all-resources) ", st))
      ]
    ]))
    error_message = "The everyday credentials must have no rights over identity (FR-011)."
  }

  assert {
    condition = alltrue(flatten([
      for name in ["terraform-ci", "terraform-ci-plan"] : [
        for st in module.identity[name].policy_statements : !strcontains(st, "terraform-state-")
      ]
    ]))
    error_message = "The everyday credentials must not reach the bootstrap or uat state stores (FR-007, FR-011)."
  }

  # FR-011 as amended by spec 005 (research R2): in ai:uat only what global needs to write the
  # permanent uat tokens and the uat-alerts topic. Nothing else, and never in a plan credential a
  # secret's contents (any same-repository branch can reach the plan credential).
  assert {
    condition = (
      toset([for st in module.identity["terraform-ci"].policy_statements : st if strcontains(st, "ai:uat")]) ==
      toset([for r in ["use vaults", "use keys", "manage secret-family", "manage ons-family"] : "Allow group terraform-ci to ${r} in compartment ai:uat"])
    )
    error_message = "terraform-ci may only use vaults and keys and manage secrets and the alert topic in ai:uat (FR-011 amended by spec 005)."
  }

  assert {
    condition = (
      toset([for st in module.identity["terraform-ci-plan"].policy_statements : st if strcontains(st, "ai:uat")]) ==
      toset([for r in ["read vaults", "read keys", "read secrets", "read ons-family"] : "Allow group terraform-ci-plan to ${r} in compartment ai:uat"])
    )
    error_message = "terraform-ci-plan may only read vault, key, secret metadata and topics in ai:uat, never secret bundles (spec 005 research R2)."
  }
}

run "everyday_apply_can_create_bastions" {
  command = plan

  # Oracle's Bastion policy reference: creating a bastion needs "read instance-agent-plugins" and
  # "inspect work-requests" beyond bastion-family (spec 003; CreateBastion returned 404 without them).
  assert {
    condition = alltrue(flatten([
      for c in ["ai:prod", "ai:dev"] : [
        anytrue([for st in module.identity["terraform-ci"].policy_statements : endswith(st, " to read instance-agent-plugins in compartment ${c}")]),
        anytrue([for st in module.identity["terraform-ci"].policy_statements : endswith(st, " to inspect work-requests in compartment ${c}")]),
      ]
    ]))
    error_message = "The everyday apply credential must hold the bastion prerequisites in ai:prod and ai:dev."
  }
}

run "plan_identities_are_read_only_except_lock_objects" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for name in ["terraform-ci-plan", "terraform-identity-plan"] : [
        for st in module.identity[name].policy_statements :
        can(regex("^Allow group [a-z-]+ to (read|inspect) ", st)) ||
        strcontains(st, "target.object.name = '*.lock'") ||
        can(regex("^Allow group [a-z-]+ to use network-security-groups in compartment [a-z:]+ where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'$", st))
      ]
    ]))
    error_message = "Plan credentials may only read, plus write lock objects and list NSG rules (spec delta D1)."
  }
}

run "everyday_plan_can_list_nsg_rules" {
  command = plan

  # OCI puts ListNetworkSecurityGroupSecurityRules under "use network-security-groups"; without it the
  # read-only drift plan of prod saw all four rules as deleted (spec 003, drift issue #17).
  assert {
    condition = alltrue([
      for c in ["ai:prod", "ai:dev"] :
      anytrue([for st in module.identity["terraform-ci-plan"].policy_statements :
      endswith(st, " to use network-security-groups in compartment ${c} where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'")])
    ])
    error_message = "The everyday plan credential must be able to list NSG rules in ai:prod and ai:dev."
  }
}

run "uat_is_confined_to_its_compartment_and_store" {
  command = plan

  assert {
    condition = alltrue([
      for st in module.identity["terraform-uat"].policy_statements :
      endswith(st, "in compartment ai:uat") ||
      contains([
        "Allow group terraform-uat to inspect compartments in tenancy",
        "Allow group terraform-uat to read objectstorage-namespaces in tenancy",
      ], st) ||
      endswith(st, "in compartment terraform where target.bucket.name = 'terraform-state-uat'")
    ])
    error_message = "The uat credential may act only in ai:uat and on terraform-state-uat (FR-013)."
  }
}

run "state_store_object_rules_name_their_bucket" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements :
        !strcontains(st, "objects in compartment terraform") || strcontains(st, "target.bucket.name = 'terraform-state")
      ]
    ]))
    error_message = "Every object rule on the terraform compartment must name its state store (FR-007)."
  }

  assert {
    condition     = length(module.state_store) == 3 && toset([for s in module.state_store : s.name]) == toset(["terraform-state", "terraform-state-bootstrap", "terraform-state-uat"])
    error_message = "Exactly the three state stores must exist (FR-006)."
  }
}

run "narrow_identities_stay_narrow" {
  command = plan

  assert {
    condition = (
      length(module.identity["dev-operator"].policy_statements) == 4 &&
      alltrue([for st in module.identity["dev-operator"].policy_statements : strcontains(st, " in compartment ai:dev")])
    )
    error_message = "The dev operator may only read and power-cycle dev instances and silence dev alarms, in ai:dev only (FR-014 as amended by spec 010)."
  }

  assert {
    condition = alltrue([
      for st in module.identity["pons"].policy_statements : can(regex("^Allow group pons to (read|inspect) ", st))
    ])
    error_message = "pons may only read (FR-017)."
  }

  assert {
    condition = alltrue(flatten([
      for name, bucket in { "app-storage-prod" = "ai-media-prod", "app-storage-staging" = "ai-media-staging" } : [
        for st in module.identity[name].policy_statements :
        strcontains(st, "in compartment ai:prod where") && strcontains(st, "target.bucket.name = '${bucket}'") &&
        length(regexall("target\\.bucket\\.name", st)) == 1
      ]
    ]))
    error_message = "Each media-storage identity reaches only its own bucket (FR-015)."
  }

  assert {
    condition = alltrue(flatten([
      for env, s in module.server_identity : [
        for st in s.policy_statements : endswith(st, "in compartment ai:${env} where target.secret.name = 'server-*'")
      ]
    ]))
    error_message = "Servers read only their own environment's server-* secrets, the tunnel tokens (FR-016; spec 006 FR-015)."
  }
}

run "rejects_pons_secret_outside_its_prefix" {
  command = plan

  variables {
    pons_secret_names = ["server-app-tunnel-token"]
  }

  expect_failures = [var.pons_secret_names]
}

# A conditional "manage groups ... where target.group.name" never matches membership reads, so the
# identity that refreshes memberships must also read groups unconditionally (T055 finding).
run "identity_can_read_the_memberships_it_manages" {
  command = plan

  assert {
    condition     = contains(module.identity["terraform-identity"].policy_statements, "Allow group terraform-identity to read groups in tenancy")
    error_message = "terraform-identity must read groups unconditionally, or every membership refreshes as deleted."
  }
}

# Spec 002 FR-019 / FR-020: the global-plan token stays read-only, and the everyday (write) token
# never gains Registrar rights.
run "global_plan_token_is_planned" {
  command = plan

  assert {
    condition     = contains(keys(module.cloudflare_token), "global-plan")
    error_message = "bootstrap must issue the read-only global-plan token."
  }
}

run "rejects_write_group_on_global_plan_token" {
  command = plan

  variables {
    global_plan_zone_permissions = ["Zone Read", "DNS Write"]
  }

  expect_failures = [var.global_plan_zone_permissions]
}

run "rejects_write_account_group_on_global_plan_token" {
  command = plan

  variables {
    global_plan_account_permissions = ["Registrar Domains Admin"]
  }

  expect_failures = [var.global_plan_account_permissions]
}

run "rejects_registrar_on_everyday_token" {
  command = plan

  variables {
    everyday_account_permissions = ["Cloudflare Tunnel Write", "Registrar Domains Admin"]
  }

  expect_failures = [var.everyday_account_permissions]
}

# Spec 017 FR-008, FR-020: the everyday token's zones are exactly the listed domains' (retired ones
# included, they stay managed), and the list adds no credential.
run "everyday_zones_follow_the_domains_list" {
  command = plan

  assert {
    condition = local.cloudflare_tokens["everyday"][1].resources == {
      "com.cloudflare.api.account.zone.0123456789abcdef0123456789abcdef" = "*"
      "com.cloudflare.api.account.zone.fedcba9876543210fedcba9876543210" = "*"
    }
    error_message = "The everyday token must cover exactly the zones of stacks/domains.yaml."
  }

  assert {
    condition = toset(keys(module.cloudflare_token)) == toset([
      "everyday", "global-plan", "bootstrap-plan", "pages-deploy", "r2-backup-prod", "r2-backup-staging",
    ])
    error_message = "The set of Cloudflare tokens changed: spec 017 adds none (FR-020)."
  }
}

# Spec 004 research R13: every everyday plan and drift run (global and prod) refreshes tunnels,
# Access objects and notification policies with the read-only global-plan token, and the everyday
# token writes notification policies. Neither token gains a right that reveals a tunnel credential.
run "prod_rights_on_cloudflare_tokens" {
  command = plan

  assert {
    condition = alltrue([
      for g in concat(var.global_plan_account_permissions, var.global_plan_zone_permissions) : endswith(g, " Read")
    ])
    error_message = "Every global-plan permission group must end in \" Read\" (spec 002 FR-020)."
  }

  assert {
    condition = alltrue([
      for g in ["Cloudflare Tunnel Read", "Access: Apps and Policies Read", "Access: Service Tokens Read", "Notifications Read"] :
      contains(var.global_plan_account_permissions, g)
    ])
    error_message = "The global-plan token must read tunnels, Access apps, policies, service tokens and notifications (spec 004 R13)."
  }

  assert {
    condition = alltrue([
      for g in ["Workers R2 Storage Read", "Pages Read"] : contains(var.global_plan_account_permissions, g)
    ])
    error_message = "The global-plan token must read R2 buckets and Pages projects, for global plans and the R2 usage check (spec 008 research R4, R5)."
  }

  assert {
    condition     = contains(var.everyday_account_permissions, "Notifications Write")
    error_message = "The everyday token must write notification policies (spec 004 R11, R13)."
  }
}

run "pons_reads_the_ci_access_token" {
  command = plan

  assert {
    condition = anytrue([
      for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = 'pons-access-ci'")
    ])
    error_message = "pons must read the CI Access service token secret pons-access-ci (spec 004 FR-015)."
  }
}

# Spec 005 research R3: branch code runs with the uat credential, so it gets only what a uat run
# builds. It cannot read secret contents, nor touch the vault, key, secrets or topic global owns.
run "pons_reads_the_mysql_admin_secret" {
  command = plan

  assert {
    condition = anytrue([
      for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = 'pons-mysql-admin'")
    ])
    error_message = "pons must read the MySQL admin secret pons-mysql-admin to create databases and users (spec 006 FR-015)."
  }
}

# Spec 009 FR-010: pons reads the outside heartbeat address to configure Alertmanager; servers never do.
run "pons_reads_the_heartbeat_address" {
  command = plan

  assert {
    condition = anytrue([
      for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = 'pons-betterstack-heartbeat'")
    ])
    error_message = "pons must read the heartbeat address secret pons-betterstack-heartbeat (spec 009 FR-010)."
  }

  assert {
    condition = !anytrue(flatten([
      for env, s in module.server_identity : [for st in s.policy_statements : strcontains(st, "pons-betterstack-heartbeat")]
    ]))
    error_message = "Servers must not read the heartbeat address (spec 009 FR-010)."
  }
}

# Spec 013 FR-010: pons reads the six backup heartbeat addresses to configure the backup jobs; servers
# never do.
run "pons_reads_the_backup_heartbeat_addresses" {
  command = plan

  variables {
    backup_heartbeat_secrets = [
      "pons-betterstack-backup-mysql-prod",
      "pons-betterstack-backup-mysql-staging",
      "pons-betterstack-backup-postgres-prod",
      "pons-betterstack-backup-postgres-staging",
      "pons-betterstack-settings-export",
      "pons-betterstack-restore-drill",
    ]
  }

  assert {
    condition = alltrue([
      for n in var.backup_heartbeat_secrets : anytrue([
        for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = '${n}'")
      ])
    ])
    error_message = "pons must read every backup heartbeat address secret (spec 013 FR-010)."
  }

  assert {
    condition = !anytrue(flatten([
      for env, s in module.server_identity : [
        for st in s.policy_statements : [for n in var.backup_heartbeat_secrets : strcontains(st, n)]
      ]
    ]))
    error_message = "Servers must not read the backup heartbeat addresses (spec 013 FR-010)."
  }
}

run "uat_credential_holds_only_what_a_run_uses" {
  command = plan

  assert {
    condition = (
      toset([for st in module.identity["terraform-uat"].policy_statements : st if endswith(st, "in compartment ai:uat")]) ==
      toset([for r in [
        "manage virtual-network-family", "manage instance-family", "manage volume-family",
        "manage bastion-family", "manage alarms", "read metrics", "read instance-agent-plugins",
        "inspect work-requests", "read secrets", "read ons-topics", "use ons-topics",
      ] : "Allow group terraform-uat to ${r} in compartment ai:uat"])
    )
    error_message = "terraform-uat must hold exactly the run families of spec 005 research R3 in ai:uat."
  }

  assert {
    condition = alltrue([
      for st in module.identity["terraform-uat"].policy_statements :
      !can(regex(" (all-resources|secret-bundles|secret-family|vaults|keys|ons-family) ", st))
    ])
    error_message = "terraform-uat must not read secret contents or manage the vault, key, secrets or topics (spec 005 research R3)."
  }
}

# Spec 011: pons holds two identities, so code from an unmerged branch can never reach production.
# Equality, not "contains": any widening of either one fails here (spec 011 research R5).
run "pons_reaches_production_only" {
  command = plan

  assert {
    condition = (
      toset(module.identity["pons"].policy_statements) == toset([
        "Allow group pons to read secret-bundles in compartment ai:prod where any {${join(", ", [for n in var.pons_secret_names : "target.secret.name = '${n}'"])}}",
        "Allow group pons to read instance-family in compartment ai:prod",
        "Allow group pons to read virtual-network-family in compartment ai:prod",
        "Allow group pons to inspect compartments in tenancy",
      ])
    )
    error_message = "pons must hold exactly its named production secrets and the production inventory, and nothing in uat or dev (spec 011 FR-001, FR-002)."
  }
}

run "pons_uat_dev_never_reaches_production" {
  command = plan

  assert {
    condition = alltrue([
      for st in module.identity["pons-uat-dev"].policy_statements :
      !strcontains(st, "ai:prod") && !strcontains(st, "compartment terraform") &&
      (!strcontains(st, "in tenancy") || st == "Allow group pons-uat-dev to inspect compartments in tenancy")
    ])
    error_message = "pons-uat-dev must hold no right in production, in the state stores or across the tenancy beyond compartment names (spec 011 FR-004)."
  }

  assert {
    condition = alltrue([
      for st in module.identity["pons-uat-dev"].policy_statements : can(regex("^Allow group pons-uat-dev to (read|inspect) ", st))
    ])
    error_message = "pons-uat-dev may only read (spec 011 FR-004)."
  }

  # Without a matching key file the module quietly creates an identity that cannot log in.
  assert {
    condition     = length(module.identity["pons-uat-dev"].api_key_fingerprints) >= 1
    error_message = "pons-uat-dev has no API key: commit bootstrap/keys/pons-uat-dev-<yyyymm>.pub.pem (spec 011 research R5)."
  }
}

run "pons_uat_dev_reads_inventory_and_one_token_each" {
  command = plan

  assert {
    condition = (
      toset(module.identity["pons-uat-dev"].policy_statements) == toset(concat(
        ["Allow group pons-uat-dev to inspect compartments in tenancy"],
        flatten([for env in ["uat", "dev"] : [
          "Allow group pons-uat-dev to read secret-bundles in compartment ai:${env} where target.secret.name = 'pons-access-ci'",
          "Allow group pons-uat-dev to read instance-family in compartment ai:${env}",
          "Allow group pons-uat-dev to read virtual-network-family in compartment ai:${env}",
        ]]),
      ))
    )
    error_message = "pons-uat-dev must list uat and dev servers and read pons-access-ci in each, and nothing else (spec 011 FR-003, FR-004)."
  }
}

# Spec 010 research R3: the dev operator sets and clears the suppression on dev's down alarm, so a
# deliberate stop raises nothing. Creating a suppression was refused while alarm create and delete
# were excluded (2026-12-11), so only moving alarms out of ai:dev stays refused, plus `read metrics`.
# No right over instances beyond power actions, and nothing outside ai:dev.
run "dev_operator_silences_only_dev_alarms" {
  command = plan

  assert {
    condition = contains(
      module.identity["dev-operator"].policy_statements,
      "Allow group dev-operator to manage alarms in compartment ai:dev where request.permission != 'ALARM_MOVE'"
    ) && contains(module.identity["dev-operator"].policy_statements, "Allow group dev-operator to read metrics in compartment ai:dev")
    error_message = "The dev operator manages dev alarms (to suppress them) but never moves them out of ai:dev, and reads dev metrics (spec 010 research R3)."
  }

  assert {
    condition = alltrue([
      for st in module.identity["dev-operator"].policy_statements :
      !can(regex(" (manage instances|manage instance-family|all-resources|secret-family|secret-bundles|secrets|vaults|keys|objects|buckets) ", st))
    ])
    error_message = "The dev operator must not manage instances or reach secrets, vaults, keys or objects (FR-014)."
  }
}

# Spec 006: prod's MySQL DB systems may only join prod's NSGs and manage their VNIC, in ai:prod.
run "mysql_db_systems_hold_only_nsg_and_vnic_in_prod" {
  command = plan

  override_resource {
    target          = module.compartment_env["prod"].oci_identity_compartment.this
    override_during = plan
    values          = { id = "ocid1.compartment.oc1..mockprod" }
  }

  assert {
    condition = alltrue([
      for st in module.mysql_identity.policy_statements :
      startswith(st, "Allow any-user to {") &&
      strcontains(st, "} in compartment ai:prod where all {request.principal.type = 'mysqldbsystem', request.resource.compartment.id = ") &&
      !can(regex("(manage|use|read|inspect) [a-z-]+ in", st))
    ])
    error_message = "MySQL DB systems may hold only named NSG and VNIC permissions in ai:prod, never a family verb (spec 006)."
  }
}

# Spec 007: the prod media key cannot delete previous versions, so the 30-day history survives a
# leaked key (FR-007a, research R4); neither media key may share or reconfigure a bucket (FR-007);
# Object Storage may run lifecycle rules on the two media buckets only (FR-011, research R6).
run "media_keys_cannot_purge_history_or_share" {
  command = plan

  assert {
    condition = contains(module.identity["app-storage-prod"].policy_statements,
    "Allow group app-storage-prod to manage objects in compartment ai:prod where all {target.bucket.name = 'ai-media-prod', request.permission != 'OBJECT_VERSION_DELETE'}")
    error_message = "The prod media key must not hold OBJECT_VERSION_DELETE on ai-media-prod (spec 007 FR-007a)."
  }

  assert {
    condition = module.identity["app-storage-staging"].policy_statements == tolist([
      "Allow group app-storage-staging to read buckets in compartment ai:prod where target.bucket.name = 'ai-media-staging'",
      "Allow group app-storage-staging to manage objects in compartment ai:prod where target.bucket.name = 'ai-media-staging'",
    ])
    error_message = "The staging media key is unchanged by spec 007."
  }

  assert {
    condition = alltrue(flatten([
      for name in ["app-storage-prod", "app-storage-staging"] : [
        for st in module.identity[name].policy_statements :
        !strcontains(st, "PAR_MANAGE") && !strcontains(st, "manage buckets") && !strcontains(st, "object-family")
      ]
    ]))
    error_message = "No media key may create share links or change bucket settings (spec 007 FR-007)."
  }

  assert {
    condition = alltrue([
      for name in ["app-storage-prod", "app-storage-staging"] : length(module.identity[name].api_key_fingerprints) == 0
    ])
    error_message = "Media identities hold no API key, so they cannot call the native API to create share links (spec 007 FR-007)."
  }

  assert {
    condition = module.storage_service_identity.policy_statements == tolist([
      "Allow service objectstorage-eu-frankfurt-1 to manage object-family in compartment ai:prod",
    ])
    error_message = "Object Storage may run lifecycle rules in ai:prod only, where the media buckets live (spec 007 FR-011)."
  }
}

# Spec 012 research R5: SMTP credentials are their own policy type (`manage users` does not cover
# them), and only the prod compartment holds the mail sender.
run "pipeline_can_manage_alert_mail" {
  command = plan

  assert {
    condition = (
      contains(module.identity["terraform-identity"].policy_statements, "Allow group terraform-identity to manage credentials in tenancy") &&
      contains(module.identity["terraform-identity-plan"].policy_statements, "Allow group terraform-identity-plan to read credentials in tenancy")
    )
    error_message = "The bootstrap credentials must manage and read SMTP credentials (spec 012 research R5)."
  }

  assert {
    condition = (
      contains(module.identity["terraform-ci"].policy_statements, "Allow group terraform-ci to manage email-family in compartment ai:prod") &&
      contains(module.identity["terraform-ci-plan"].policy_statements, "Allow group terraform-ci-plan to read email-family in compartment ai:prod")
    )
    error_message = "The everyday credentials must manage and read the mail service in ai:prod (spec 012 research R5)."
  }

  assert {
    condition = alltrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements :
        !can(regex(" (email-[a-z-]+|approved-senders|suppressions|custom-return-path) ", st)) || can(regex(" in compartment ai:prod($| )", st))
      ]
    ]))
    error_message = "No identity may hold a mail right outside ai:prod (spec 012 research R5)."
  }

  assert {
    condition = alltrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements : !strcontains(st, " credentials in ")
      ] if !contains(["terraform-identity", "terraform-identity-plan"], name)
    ]))
    error_message = "Only the bootstrap credentials may touch SMTP credentials (spec 012 research R5)."
  }
}

# Spec 012 US3: the mail credential can do nothing except send from the one address.
run "alert_mail_can_only_send" {
  command = plan

  assert {
    condition = jsonencode(module.identity["alert-mail"].policy_statements) == jsonencode([
      "Allow group alert-mail to use approved-senders in compartment ai:prod where target.approved-sender.emailaddress = 'monitoring@alerts.appliedintelligent.com'",
    ])
    error_message = "alert-mail holds exactly one right: sending from the one approved address (spec 012 FR-007)."
  }

  assert {
    condition = (
      join(",", module.identity["alert-mail"].credential_types) == "smtp" &&
      [for k in module.identity["alert-mail"].keys : k.kind] == ["oci-smtp-credential"]
    )
    error_message = "alert-mail has one SMTP credential and no API or S3 key (spec 012 FR-007)."
  }

  assert {
    condition = alltrue([
      for name, i in merge(module.identity, module.server_identity) :
      name == "alert-mail" || !contains(try(i.credential_types, []), "smtp")
    ])
    error_message = "No other identity may use SMTP credentials (spec 012 FR-007)."
  }
}

# Spec 012 US4: one secret, one reader.
run "only_pons_production_reads_the_mail_credential" {
  command = plan

  assert {
    condition = anytrue([
      for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = 'pons-alert-mail-smtp'")
    ])
    error_message = "pons must read pons-alert-mail-smtp to configure Alertmanager (spec 012 FR-008)."
  }

  assert {
    condition = !anytrue(flatten([
      [for st in module.identity["pons-uat-dev"].policy_statements : strcontains(st, "alert-mail") || strcontains(st, "ai:prod")],
      [for env, s in module.server_identity : [for st in s.policy_statements : strcontains(st, "alert-mail")]],
    ]))
    error_message = "Neither pons-uat-dev nor any server may read the mail credential (spec 012 FR-009)."
  }
}

run "rejects_an_empty_mail_credential_list" {
  command = plan

  variables {
    alert_mail_credentials = []
  }

  expect_failures = [var.alert_mail_credentials]
}

# Spec 015: the everyday credentials manage repositories in ai:prod only (research R4, R10).
run "pipeline_can_manage_registry_repositories" {
  command = plan

  assert {
    condition = (
      contains(module.identity["terraform-ci"].policy_statements, "Allow group terraform-ci to manage repos in compartment ai:prod") &&
      contains(module.identity["terraform-ci-plan"].policy_statements, "Allow group terraform-ci-plan to read repos in compartment ai:prod")
    )
    error_message = "terraform-ci must manage, and terraform-ci-plan read, repos in ai:prod (spec 015 research R10)."
  }

  assert {
    condition = !anytrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements : can(regex(" repos in (tenancy|compartment ai:(dev|uat)|compartment ai$|compartment ai )", st))
      ]
    ]))
    error_message = "No identity may hold repos outside ai:prod (spec 015 FR-001, FR-018)."
  }
}

# Spec 015 FR-010: auth tokens for the two registry identities only.
run "only_registry_identities_use_auth_tokens" {
  command = plan

  assert {
    condition = (
      join(",", module.identity["registry-publish"].credential_types) == "auth-token" &&
      join(",", module.identity["registry-fetch"].credential_types) == "auth-token" &&
      join(",", module.identity["registry-cleanup"].credential_types) != "auth-token"
    )
    error_message = "registry-publish and registry-fetch use auth tokens only (spec 015 data-model.md Identities)."
  }

  assert {
    condition = alltrue([
      for name, i in merge(module.identity, module.server_identity) :
      contains(["registry-publish", "registry-fetch"], name) || !contains(try(i.credential_types, []), "auth-token")
    ])
    error_message = "No other identity may use auth tokens (spec 015 FR-010)."
  }
}

# Spec 015 US3: each registry identity holds the narrowest rights of research R4, R5, R8.
run "registry_identities_hold_narrow_rights" {
  command = plan

  assert {
    condition = jsonencode(module.identity["registry-fetch"].policy_statements) == jsonencode([
      "Allow group registry-fetch to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
    ])
    error_message = "registry-fetch may only read repositories under fabrica in ai:prod (spec 015 FR-008)."
  }

  assert {
    condition = jsonencode(module.identity["registry-publish"].policy_statements) == jsonencode([
      "Allow group registry-publish to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
      "Allow group registry-publish to manage repos in compartment ai:prod where target.repo.name = /fabrica*/",
    ])
    error_message = "registry-publish may manage repositories under fabrica in ai:prod only, limited by name (research V3, third result: Oracle refuses pushes under permission conditions); nothing outside fabrica (spec 015 FR-007, research R4)."
  }

  assert {
    condition = !anytrue([
      for st in module.identity["registry-publish"].policy_statements :
      strcontains(st, "REPOSITORY_CREATE") || strcontains(st, "REPOSITORY_DELETE") || strcontains(st, "REPOSITORY_MANAGE")
    ])
    error_message = "registry-publish must not create, delete or manage repositories (spec 015 FR-002, FR-004)."
  }

  assert {
    condition = jsonencode(module.identity["registry-cleanup"].policy_statements) == jsonencode([
      "Allow group registry-cleanup to inspect repos in compartment ai:prod",
      "Allow group registry-cleanup to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
      "Allow group registry-cleanup to manage repos in compartment ai:prod where all {target.repo.name = /fabrica*/, request.permission = 'REPOSITORY_UPDATE', request.operation = 'DeleteContainerImage'}",
      "Allow group registry-cleanup to read buckets in compartment ai:prod where any {target.bucket.name = 'ai-media-prod', target.bucket.name = 'ai-media-staging'}",
      "Allow group registry-cleanup to read objectstorage-namespaces in tenancy",
      "Allow group registry-cleanup to inspect ons-topics in compartment ai:prod",
      "Allow group registry-cleanup to use ons-topics in compartment ai:prod where request.permission = 'ONS_TOPIC_PUBLISH'",
    ])
    error_message = "registry-cleanup may only delete images under fabrica, read the two media bucket sizes and publish its warning (spec 015 research R5, R8)."
  }

  assert {
    condition = (
      # API key only; empty until the owner commits keys/registry-cleanup-<yyyymm>.pub.pem (T003).
      alltrue([for t in module.identity["registry-cleanup"].credential_types : t == "api"]) &&
      length(module.identity["registry-publish"].api_key_fingerprints) == 0 &&
      length(module.identity["registry-fetch"].api_key_fingerprints) == 0
    )
    error_message = "registry-cleanup uses an API key only; the token identities hold no API key (spec 015 FR-010)."
  }
}

# Spec 015 US3, FR-015, FR-016: one reader for the fetching token, none for the publishing token.
run "only_pons_production_reads_the_registry_fetch_token" {
  command = plan

  assert {
    condition = anytrue([
      for st in module.identity["pons"].policy_statements : strcontains(st, "target.secret.name = 'pons-registry-fetch'")
    ])
    error_message = "pons must read pons-registry-fetch to log production servers in (spec 015 FR-015)."
  }

  assert {
    condition = !anytrue(flatten([
      [for st in module.identity["pons-uat-dev"].policy_statements : strcontains(st, "registry")],
      [for env, s in module.server_identity : [for st in s.policy_statements : strcontains(st, "registry")]],
    ]))
    error_message = "Neither pons-uat-dev nor any server may read a registry token (spec 015 FR-015, FR-018)."
  }

  assert {
    condition = !anytrue(flatten([
      for name, i in module.identity : [
        for st in i.policy_statements : strcontains(st, "'registry-publish'")
      ]
    ]))
    error_message = "No identity's policy names the registry-publish secret: only the owner reads it (spec 015 FR-016)."
  }
}

run "rejects_an_empty_registry_token_list" {
  command = plan

  variables {
    registry_fetch_tokens = []
  }

  expect_failures = [var.registry_fetch_tokens]
}
