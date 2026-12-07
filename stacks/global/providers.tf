# CI authenticates with an OCI config-file profile written from the environment's secrets:
# terraform-ci-plan in everyday-plan, terraform-ci in everyday-apply. No key is ever in code.
provider "oci" {
  region              = var.region
  config_file_profile = var.oci_profile
}

# Token from CLOUDFLARE_API_TOKEN: the read-only global-plan token in plan and drift jobs, the
# everyday token in apply (spec 002 research.md R6).
provider "cloudflare" {}

# No settings; used by modules/domains to read registration settings.
provider "http" {}
