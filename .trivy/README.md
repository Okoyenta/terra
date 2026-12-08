# Custom trivy checks

Trivy's built-in checks cover almost nothing for OCI, so these enforce constitution III
(Zero Public Exposure) and IV (Environment Isolation) on raw Terraform:

| Id | Fails on |
|---|---|
| TERRA-OCI-001 | `oci_objectstorage_bucket` with `access_type` other than `NoPublicAccess` |
| TERRA-OCI-002 | any `oci_core_public_ip` |
| TERRA-OCI-003 | any `oci_core_internet_gateway` |
| TERRA-OCI-004 | an NSG rule with `direction = INGRESS` from `0.0.0.0/0` or `::/0` |
| TERRA-OCI-005 | an `oci_core_subnet` without `prohibit_public_ip_on_vnic = true` |
| TERRA-OCI-006 | any `oci_core_drg`, `oci_core_drg_attachment`, `oci_core_local_peering_gateway` or `oci_core_remote_peering_connection` |
| TERRA-OCI-007 | any `oci_bastion_session` |
| TERRA-OCI-009 | an `oci_mysql_mysql_db_system` that sets `mysql_version`; any `oci_mysql_heat_wave_cluster`; any `mysql_*` resource or `provider "mysql"` (spec 006 FR-004, FR-005, FR-007) |

TERRA-OCI-008 was reserved by spec 004 for instance hardening. No rego file holds it, because those
rules sit in nested blocks; the `server` module tests assert them instead.

The MySQL DB system's nested blocks are invisible here too: its deletion protection, backups and
maintenance window are asserted by `modules/mysql/tests`, and its `lifecycle.ignore_changes`
(version, configuration, admin password, availability domain) by
`scripts/tests/mysql-lifecycle.test.sh`, which `scripts/run-tests.sh` runs (spec 006 research R4).

Trivy's raw input has no nested blocks, so rules inside nested blocks (instance
`create_vnic_details.assign_public_ip = false`, `instance_options.are_legacy_imds_endpoints_disabled
= true`, security-list `ingress_security_rules`) are asserted by the `server` and `network` module
tests instead (`modules/network/tests`: `default_security_list_empty`, `no_inbound_from_outside`).
NSG rules built with `for_each` from a map are also invisible here (their values are
expressions), so the network module's rule values are proved by the same tests.

`fixtures/public-exposure/` and `fixtures/mysql-unprotected/` are known-bad configurations;
`checks.yml` fails if trivy stops flagging every resource in them.
