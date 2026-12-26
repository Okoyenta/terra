# Every non-human OCI identity and its rights (research.md R5, data-model.md Identity and
# Permission rule). Statements use the token GROUP for the identity's own group; the ci-identity
# module refuses any statement that names another principal.
# bootstrap/tests/invariants.tftest.hcl asserts the security properties of these statements.

locals {
  key_files = fileset(path.module, "keys/*.pub.pem")

  # Public keys per identity: keys/<identity>-<yyyymm>.pub.pem, or <identity>-<yyyymm>-<n>.pub.pem for
  # a second key in the same month (data-model.md Identity.api_public_keys).
  api_keys = {
    for name in concat(keys(local.identities), keys(local.registry_identities)) : name => {
      for f in local.key_files : basename(f) => file("${path.module}/${f}")
      if can(regex("^${name}-[0-9]{6}(-[0-9]+)?\\.pub\\.pem$", basename(f)))
    }
  }

  # Resource families the everyday credential manages in prod and dev. No identity family, ever.
  everyday_families = [
    "virtual-network-family",
    "instance-family",
    "volume-family",
    "object-family",
    "mysql-family",
    "vaults",
    "keys",
    "secret-family",
    "alarms",
    "metrics",
    "ons-family",
    "bastion-family",
  ]
  everyday_compartments = ["ai:prod", "ai:dev"]

  # Creating a secret needs `use vaults` as well as `use keys` (OCI Vault policy reference); `read
  # vaults` alone returns 404-NotAuthorizedOrNotFound (global apply 2026-12-08). `use vaults` cannot
  # create, delete or move a vault.
  # global writes the permanent uat pieces into ai:uat: the uat tunnel token and the uat-ci Access
  # token (vault secrets) and the uat-alerts topic. Nothing else there (spec 001 FR-011 as amended by
  # spec 005; spec 005 research R2). The plan credential reads secret metadata, never contents: any
  # same-repository branch can reach it.
  everyday_uat_apply = ["use vaults", "use keys", "manage secret-family", "manage ons-family"]
  everyday_uat_plan  = ["read vaults", "read keys", "read secrets", "read ons-family"]

  # What a uat run builds, and no more (spec 005 research R3). Branch code runs with this credential,
  # so it may not read secret contents or touch the vault, key, secrets or topic that global owns.
  uat_run_rights = [
    "manage virtual-network-family",
    "manage instance-family",
    "manage volume-family",
    "manage bastion-family",
    "manage alarms",
    "read metrics",
    "read instance-agent-plugins",
    "inspect work-requests",
    "read secrets",    # find server-uat-tunnel-token and pons-access-ci by name (metadata only)
    "read ons-topics", # find uat-alerts by name
    "use ons-topics",  # an alarm's destination (verify at the first create; fallback use ons-family)
  ]

  # What pons's tag-based dynamic inventory reads, per environment (FR-017, D2). Both pons identities
  # take it, each for its own environments only (spec 011 research R2).
  pons_inventory = {
    for env in ["prod", "uat", "dev"] : env => [
      "Allow group GROUP to read instance-family in compartment ai:${env}",
      "Allow group GROUP to read virtual-network-family in compartment ai:${env}",
    ]
  }

  # A credential that can plan must also take the state lock: it may write lock objects only.
  plan_lock_rule = "Allow group GROUP to manage objects in compartment terraform where all {target.bucket.name = '%s', target.object.name = '*.lock'}"

  identities = {
    # --- Everyday CI (global, prod, dev): no rights over identity (FR-011) ---
    "terraform-ci" = {
      description = "Everyday CI apply credential for global, prod and dev; held in GitHub environment everyday-apply."
      api         = true
      statements = concat(
        [for pair in setproduct(local.everyday_families, local.everyday_compartments) :
        "Allow group GROUP to manage ${pair[0]} in compartment ${pair[1]}"],
        # Creating a bastion also needs these (Oracle's Bastion policy reference: "Read compute
        # instance agent plugins; Inspect work requests"); without them CreateBastion returns
        # 404-NotAuthorizedOrNotFound (spec 003, prod apply 2026-12-07).
        flatten([for c in local.everyday_compartments : [
          "Allow group GROUP to read instance-agent-plugins in compartment ${c}",
          "Allow group GROUP to inspect work-requests in compartment ${c}",
        ]]),
        [for r in local.everyday_uat_apply : "Allow group GROUP to ${r} in compartment ai:uat"],
        [
          # global creates the alert mail sender in ai:prod (spec 012 research R2, R5). Not in
          # everyday_families: dev has no mail.
          "Allow group GROUP to manage email-family in compartment ai:prod",
          # prod creates the app image repositories (spec 015 research R10). Not in everyday_families:
          # dev and uat have no registry.
          "Allow group GROUP to manage repos in compartment ai:prod",
          "Allow group GROUP to manage usage-budgets in tenancy",
          "Allow group GROUP to inspect compartments in tenancy",
          "Allow group GROUP to read objectstorage-namespaces in tenancy",
          "Allow group GROUP to read buckets in compartment terraform where target.bucket.name = 'terraform-state'",
          "Allow group GROUP to manage objects in compartment terraform where target.bucket.name = 'terraform-state'",
        ],
      )
    }

    "terraform-ci-plan" = {
      description = "Everyday CI read-only plan credential; held in GitHub environment everyday-plan (spec delta D1)."
      api         = true
      statements = concat(
        [for pair in setproduct(local.everyday_families, local.everyday_compartments) :
        "Allow group GROUP to read ${pair[0]} in compartment ${pair[1]}"],
        # Listing an NSG's rules is a "use" permission in OCI; without it a read-only refresh sees
        # every rule as deleted and plans to recreate it. Narrowed to that one list permission.
        [for c in local.everyday_compartments :
        "Allow group GROUP to use network-security-groups in compartment ${c} where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'"],
        [for r in local.everyday_uat_plan : "Allow group GROUP to ${r} in compartment ai:uat"],
        [
          "Allow group GROUP to read email-family in compartment ai:prod",
          "Allow group GROUP to read repos in compartment ai:prod",
          "Allow group GROUP to read usage-budgets in tenancy",
          "Allow group GROUP to inspect compartments in tenancy",
          "Allow group GROUP to read objectstorage-namespaces in tenancy",
          "Allow group GROUP to read buckets in compartment terraform where target.bucket.name = 'terraform-state'",
          "Allow group GROUP to read objects in compartment terraform where target.bucket.name = 'terraform-state'",
          format(local.plan_lock_rule, "terraform-state"),
        ],
      )
    }

    # --- Identity CI (bootstrap only): the root of trust (FR-012) ---
    # It can manage policies in the tenancy, so it is admin-equivalent (plan.md Complexity
    # Tracking). The name guards stop accidents against the admin group and policy; they are not
    # a security boundary.
    "terraform-identity" = {
      description = "Bootstrap apply credential; held only in GitHub environment identity-apply."
      api         = true
      statements = [
        "Allow group GROUP to manage users in tenancy",
        # SMTP credentials are a policy type of their own, which `manage users` does not cover
        # (spec 012 research R5).
        "Allow group GROUP to manage credentials in tenancy",
        "Allow group GROUP to manage groups in tenancy where target.group.name != 'Administrators'",
        # Membership reads carry no target.group.name, so the conditional rule above never matches
        # them; without this, refresh sees every membership as gone (found in the T055 proof).
        "Allow group GROUP to read groups in tenancy",
        "Allow group GROUP to manage dynamic-groups in tenancy",
        "Allow group GROUP to manage policies in tenancy where target.policy.name != 'Tenant Admin Policy'",
        "Allow group GROUP to manage compartments in tenancy",
        "Allow group GROUP to read objectstorage-namespaces in tenancy",
        "Allow group GROUP to manage vaults in compartment ai",
        "Allow group GROUP to manage keys in compartment ai",
        "Allow group GROUP to manage secret-family in compartment ai",
        "Allow group GROUP to manage buckets in compartment terraform",
        "Allow group GROUP to manage objects in compartment terraform where target.bucket.name = 'terraform-state-bootstrap'",
        "Allow group GROUP to manage alarms in compartment terraform",
        "Allow group GROUP to read metrics in compartment terraform",
        "Allow group GROUP to manage ons-family in compartment terraform",
      ]
    }

    "terraform-identity-plan" = {
      description = "Bootstrap read-only plan credential; held in GitHub environment identity-plan (spec delta D1)."
      api         = true
      statements = [
        "Allow group GROUP to read users in tenancy",
        "Allow group GROUP to read credentials in tenancy",
        "Allow group GROUP to read groups in tenancy",
        "Allow group GROUP to read dynamic-groups in tenancy",
        "Allow group GROUP to read policies in tenancy",
        "Allow group GROUP to read compartments in tenancy",
        "Allow group GROUP to read objectstorage-namespaces in tenancy",
        "Allow group GROUP to read vaults in compartment ai",
        "Allow group GROUP to read keys in compartment ai",
        "Allow group GROUP to read secret-family in compartment ai",
        "Allow group GROUP to read buckets in compartment terraform",
        "Allow group GROUP to read objects in compartment terraform where target.bucket.name = 'terraform-state-bootstrap'",
        format(local.plan_lock_rule, "terraform-state-bootstrap"),
        "Allow group GROUP to read alarms in compartment terraform",
        "Allow group GROUP to read metrics in compartment terraform",
        "Allow group GROUP to read ons-family in compartment terraform",
      ]
    }

    # --- uat: confined to its compartment and its own store (FR-013), narrowed to a run (spec 005 R3) ---
    "terraform-uat" = {
      description = "uat create/destroy credential; held in GitHub environment uat."
      api         = true
      statements = concat([for r in local.uat_run_rights : "Allow group GROUP to ${r} in compartment ai:uat"], [
        "Allow group GROUP to inspect compartments in tenancy",
        "Allow group GROUP to read objectstorage-namespaces in tenancy",
        "Allow group GROUP to read buckets in compartment terraform where target.bucket.name = 'terraform-state-uat'",
        "Allow group GROUP to manage objects in compartment terraform where target.bucket.name = 'terraform-state-uat'",
      ])
    }

    # --- dev operator: start and stop the dev server, and silence its down alarm while it is stopped
    # on purpose (FR-014 as amended by spec 010) ---
    "dev-operator" = {
      description = "Starts and stops the dev server and suppresses its alarms while stopped; held in GitHub environment dev-operator."
      api         = true
      statements = [
        "Allow group GROUP to read instances in compartment ai:dev",
        "Allow group GROUP to use instances in compartment ai:dev where request.permission = 'INSTANCE_POWER_ACTIONS'",
        # Alarm suppressions (spec 010 research R3). OCI's policy reference does not list
        # CreateAlarmSuppression; with create and delete excluded it was refused (dev.yml run
        # 48760533202, 2026-12-11), so only moving alarms out of ai:dev stays refused, and
        # `read metrics` is added as OCI pairs it with `manage alarms`. Monitoring has no per-alarm
        # condition: this covers every dev alarm; any changed alarm shows in the weekly drift check.
        "Allow group GROUP to manage alarms in compartment ai:dev where request.permission != 'ALARM_MOVE'",
        "Allow group GROUP to read metrics in compartment ai:dev",
      ]
    }

    # --- pons, production: named secrets, plus inventory reads for its tag-based dynamic inventory
    # (FR-017, D2). Staging runs on the production servers, so it belongs here. Held by pons only in
    # environments that accept `main` (spec 011; docs/pons/credentials.md) ---
    "pons" = {
      description = "pons (Ansible), production only: reads its named secrets and the server inventory; key held in pons's GitHub environments staging, prod and shared."
      api         = true
      statements = concat(
        [
          "Allow group GROUP to read secret-bundles in compartment ai:prod where any {${join(", ", [for n in var.pons_secret_names : "target.secret.name = '${n}'"])}}",
          "Allow group GROUP to inspect compartments in tenancy",
        ],
        local.pons_inventory["prod"],
      )
    }

    # --- pons, uat and dev: unmerged branches run with this one, so it never names ai:prod. It reads
    # the inventory and one secret per environment, the Access token that opens ssh-uat or ssh-dev
    # (spec 011 FR-003, FR-004) ---
    "pons-uat-dev" = {
      description = "pons (Ansible), uat and dev only: reads their server inventory and Access tokens; key held in pons's GitHub environments uat and dev."
      api         = true
      statements = concat(
        ["Allow group GROUP to inspect compartments in tenancy"],
        flatten([for env in ["uat", "dev"] : concat(
          ["Allow group GROUP to read secret-bundles in compartment ai:${env} where target.secret.name = 'pons-access-ci'"],
          local.pons_inventory[env],
        )]),
      )
    }

    # --- Media storage: one bucket each (FR-015) ---
    "app-storage-prod" = {
      description = "S3-compatible access to ai-media-prod only; key stored in the prod vault for pons."
      api         = false
      statements = [
        "Allow group GROUP to read buckets in compartment ai:prod where target.bucket.name = 'ai-media-prod'",
        # Everything on objects except deleting a previous version, so the 30-day history survives a
        # leaked key; only the lifecycle rule and the owner remove old versions (spec 007 FR-007a,
        # research R4). Fallback if OCI refuses `!=`: {OBJECT_INSPECT, OBJECT_READ, OBJECT_CREATE,
        # OBJECT_OVERWRITE, OBJECT_DELETE} with the same bucket condition.
        "Allow group GROUP to manage objects in compartment ai:prod where all {target.bucket.name = 'ai-media-prod', request.permission != 'OBJECT_VERSION_DELETE'}",
      ]
    }

    "app-storage-staging" = {
      description = "S3-compatible access to ai-media-staging only; key stored in the prod vault for pons."
      api         = false
      statements = [
        "Allow group GROUP to read buckets in compartment ai:prod where target.bucket.name = 'ai-media-staging'",
        "Allow group GROUP to manage objects in compartment ai:prod where target.bucket.name = 'ai-media-staging'",
      ]
    }

    # --- Alert mail: send from one address, nothing else. It has no API key, so even the read part of
    # `use` is out of reach (spec 012 research R4). global creates the sender ---
    "alert-mail" = {
      description = "Sends production alert mail from ${var.alert_mail_sender} only; credential stored in the prod vault for pons."
      api         = false
      statements = [
        "Allow group GROUP to use approved-senders in compartment ai:prod where target.approved-sender.emailaddress = '${var.alert_mail_sender}'",
      ]
    }
  }

  # Registry for fabrica's app images (spec 015). target.repo.name matches the repository path, so
  # /fabrica*/ covers every fabrica/<app>. Rights per research R4: Oracle gives push and image delete
  # the same permission (REPOSITORY_UPDATE), so deletes are refused by operation name.

  registry_identities = {
    # --- Publishing: fabrica's release job pushes versions and moves deploy labels; it cannot create
    # a repository, delete one or make one public. It CAN delete versions: Oracle gives a push and a
    # version delete the same permission, REPOSITORY_UPDATE, and the registry protocol's requests carry
    # no `request.operation`, so the earlier exclusions (`request.operation != 'DeleteContainerImage'`
    # ...) made the push statement false and Oracle refused every push (proof run 2026-12-26). This is
    # research V3's fallback, a recorded exception (plan.md Complexity Tracking), the owner's decision.
    # Oracle also refused every push with `request.permission` conditions (update alone, then read and
    # update together, #110, #111); without any condition the push worked (diagnostic #112, reverted by
    # #114). So the push statement is limited by repository name only: under fabrica/* the publisher can
    # also delete a repository or make one public (owner's decision; research V3, third result). It still
    # cannot create one in ai:prod, nor touch anything outside fabrica/* ---
    "registry-publish" = {
      description = "Publishes fabrica's app images to fabrica/* in ai:prod; token in the prod vault as registry-publish, copied by the owner into fabrica."
      api         = false
      statements = [
        # Login and pull.
        "Allow group GROUP to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
        # Push and label moves, limited by name only (see above).
        "Allow group GROUP to manage repos in compartment ai:prod where target.repo.name = /fabrica*/",
      ]
    }

    # --- Fetching: production servers, through pons, download versions; nothing else ---
    "registry-fetch" = {
      description = "Fetches fabrica's app images from fabrica/* in ai:prod; token in the prod vault for pons."
      api         = false
      statements = [
        "Allow group GROUP to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
      ]
    }

    # --- Clean-up: the daily registry-cleanup workflow deletes images the rule does not keep, and
    # warns when storage nears the free allowance (research R5, R8). Listing needs inspect without a
    # repository name; the only change it may make is DeleteContainerImage (verify V4) ---
    "registry-cleanup" = {
      description = "Deletes old fabrica images and checks storage; key held in GitHub environment registry-cleanup."
      api         = true
      statements = [
        "Allow group GROUP to inspect repos in compartment ai:prod",
        "Allow group GROUP to read repos in compartment ai:prod where target.repo.name = /fabrica*/",
        "Allow group GROUP to manage repos in compartment ai:prod where all {target.repo.name = /fabrica*/, request.permission = 'REPOSITORY_UPDATE', request.operation = 'DeleteContainerImage'}",
        "Allow group GROUP to read buckets in compartment ai:prod where any {target.bucket.name = 'ai-media-prod', target.bucket.name = 'ai-media-staging'}",
        "Allow group GROUP to read objectstorage-namespaces in tenancy",
        "Allow group GROUP to inspect ons-topics in compartment ai:prod",
        "Allow group GROUP to use ons-topics in compartment ai:prod where request.permission = 'ONS_TOPIC_PUBLISH'",
      ]
    }
  }

  # Where each registry token is delivered (spec 015 data-model.md Secrets).
  registry_secrets = {
    "registry-publish" = { secret_name = "registry-publish", labels = var.registry_publish_tokens }
    "registry-fetch"   = { secret_name = "pons-registry-fetch", labels = var.registry_fetch_tokens }
  }

  # Where each media-storage identity's S3 key is delivered (contracts/vault-secrets.md).
  storage_secrets = {
    "app-storage-prod"    = { secret_name = "pons-media-prod-s3", bucket = "ai-media-prod" }
    "app-storage-staging" = { secret_name = "pons-media-staging-s3", bucket = "ai-media-staging" }
  }
}

module "identity" {
  source   = "../modules/ci-identity"
  for_each = merge(local.identities, local.registry_identities)

  name              = each.key
  description       = each.value.description
  email             = replace(var.alert_email, "@", "+${each.key}@")
  tenancy_ocid      = var.tenancy_ocid
  api_public_keys   = each.value.api ? local.api_keys[each.key] : {}
  policy_statements = each.value.statements

  customer_secret_key = contains(keys(local.storage_secrets), each.key)
  vault_secret = contains(keys(local.storage_secrets), each.key) ? {
    compartment_id = module.compartment_env["prod"].id
    vault_id       = module.vault["prod"].vault_id
    key_id         = module.vault["prod"].key_id
    secret_name    = local.storage_secrets[each.key].secret_name
    endpoint       = local.s3_endpoint
    bucket         = local.storage_secrets[each.key].bucket
  } : null

  # Mail credential for production alerts (spec 012).
  smtp_credentials = each.key == "alert-mail" ? var.alert_mail_credentials : []
  smtp_secret = each.key == "alert-mail" ? {
    compartment_id = module.compartment_env["prod"].id
    vault_id       = module.vault["prod"].vault_id
    key_id         = module.vault["prod"].key_id
    secret_name    = "pons-alert-mail-smtp"
    host           = "smtp.email.${var.region}.oci.oraclecloud.com"
    port           = 587
    from           = var.alert_mail_sender
  } : null

  # Registry login tokens (spec 015).
  auth_tokens = contains(keys(local.registry_secrets), each.key) ? local.registry_secrets[each.key].labels : []
  auth_token_secret = contains(keys(local.registry_secrets), each.key) ? {
    compartment_id    = module.compartment_env["prod"].id
    vault_id          = module.vault["prod"].vault_id
    key_id            = module.vault["prod"].key_id
    secret_name       = local.registry_secrets[each.key].secret_name
    registry          = local.registry_host
    username          = "${data.oci_objectstorage_namespace.this.namespace}/${each.key}"
    repository_prefix = "${data.oci_objectstorage_namespace.this.namespace}/fabrica/"
  } : null

  tags = local.tags

  # Policies name compartments by path (ai:prod), so they must exist first.
  depends_on = [module.compartment_env, module.compartment_terraform]
}
