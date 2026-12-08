# CI authenticates with an OCI config-file profile written from the uat environment's secrets:
# terraform-uat, confined to ai/uat and terraform-state-uat. No key is ever in code.
provider "oci" {
  region              = var.region
  config_file_profile = var.oci_profile
}
