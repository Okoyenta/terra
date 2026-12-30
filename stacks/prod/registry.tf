# Private image registry for fabrica's apps (spec 015). The app list below is the one place to add an
# app: one entry = one private repository fabrica/<app>, applied before fabrica's first push (runbook
# registry-app-add). The tokens are bootstrap's: registry-publish (owner -> fabrica) and
# pons-registry-fetch (pons, production only). Old images are removed by registry-cleanup.yml, which
# also warns when registry plus media storage nears the free 20 GiB (research R5, R8).
#
# Needs bootstrap's `manage repos in compartment ai:prod` for terraform-ci (spec 015 PR 1).

module "registry" {
  source = "../../modules/registry"

  env            = "prod"
  compartment_id = local.compartment_id
  region         = var.region

  apps = {
    pons-test = { description = "pons's test image, used to prove fetching on production servers (pons brief 7)." }
    # Every hosted site that runs as a program shares this one (spec 017). The clean-up holds it.
    sites = { description = "Images of hosted sites, rebuilt for arm64 by fabrica (spec 017)." }
  }

  tags = local.tags
}

# Written by bootstrap (spec 015 PR 1); read here as metadata only, for the handover output.
data "oci_vault_secrets" "registry_fetch" {
  compartment_id = local.compartment_id
  vault_id       = local.vault.vault_id
  name           = "pons-registry-fetch"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.secrets) == 1
      error_message = "Expected exactly one active pons-registry-fetch in prod-vault; apply bootstrap (spec 015 PR 1) first."
    }
  }
}
