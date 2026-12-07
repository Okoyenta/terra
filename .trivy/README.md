# Custom trivy checks

Trivy's built-in checks cover almost nothing for OCI, so these enforce constitution III
(Zero Public Exposure) on raw Terraform:

| Id | Fails on |
|---|---|
| TERRA-OCI-001 | `oci_objectstorage_bucket` with `access_type` other than `NoPublicAccess` |
| TERRA-OCI-002 | any `oci_core_public_ip` |
| TERRA-OCI-003 | any `oci_core_internet_gateway` |
| TERRA-OCI-004 | an NSG rule with `direction = INGRESS` from `0.0.0.0/0` or `::/0` |

Trivy's raw input has no nested blocks, so rules inside nested blocks (instance
`create_vnic_details.assign_public_ip = false`, `instance_options.are_legacy_imds_endpoints_disabled
= true`, security-list `ingress_security_rules`) are asserted by the `server` and `network` module
tests instead.

`fixtures/public-exposure/` is a known-bad configuration; `checks.yml` fails if trivy stops flagging
every resource in it.
