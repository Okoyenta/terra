# Global state lives in the stacks store, one key per stack (constitution, Technical Constraints).
# Namespace, region and profile are partial config given at init (CI: OCI_NAMESPACE / OCI_REGION
# secrets and the CI profile), never written here.
terraform {
  backend "oci" {
    bucket = "terraform-state"
    key    = "stacks/global/terraform.tfstate"
  }
}
