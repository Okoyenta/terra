# Bootstrap state lives in its own private, versioned bucket, reachable only by the identity
# credentials and the owner (FR-007). Namespace, region and profile are partial config given at
# init (CI: OCI_NAMESPACE / OCI_REGION secrets and the CI profile), never written here.
terraform {
  backend "oci" {
    bucket = "terraform-state-bootstrap"
    key    = "bootstrap/terraform.tfstate"
  }
}
