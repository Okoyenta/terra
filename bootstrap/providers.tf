# The laptop run and CI both authenticate with an OCI config-file profile: the owner's own profile
# for the first run, a profile written from the environment's secrets in CI. No key is ever in code.
provider "oci" {
  region              = var.region
  config_file_profile = var.oci_profile
}

# Authenticated by CLOUDFLARE_API_TOKEN = the hand-made token-creator, held only in identity-apply
# (and given to identity-plan as a read-only token for plans).
provider "cloudflare" {}
