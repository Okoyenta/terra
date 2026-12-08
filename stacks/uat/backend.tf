# uat state lives in its own store, readable only by the uat credential (constitution VI; spec 005
# FR-006). Namespace, region and profile are partial config given at init (CI: the uat
# environment's secrets and the CI profile), never written here.
terraform {
  backend "oci" {
    bucket = "terraform-state-uat"
    key    = "stacks/uat/terraform.tfstate"
  }
}
