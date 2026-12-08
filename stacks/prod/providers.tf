# CI authenticates with an OCI config-file profile written from the environment's secrets:
# terraform-ci-plan in everyday-plan, terraform-ci in everyday-apply. No key is ever in code.
provider "oci" {
  region              = var.region
  config_file_profile = var.oci_profile
}

# Token from CLOUDFLARE_API_TOKEN: the read-only global-plan token in plan and drift jobs, the
# everyday token in apply (spec 004 research R13).
provider "cloudflare" {}

# Token from BETTERUPTIME_API_TOKEN (spec 004 research R12; plan.md Complexity Tracking).
provider "betteruptime" {}
