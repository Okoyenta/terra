# Prod state lives in the stacks store under its own key (constitution IV, Technical Constraints).
# Namespace, region and profile are partial config given at init (CI: OCI_NAMESPACE / OCI_REGION
# secrets and the CI profile), never written here.
terraform {
  backend "oci" {
    bucket = "terraform-state"
    key    = "stacks/prod/terraform.tfstate"
  }
}
