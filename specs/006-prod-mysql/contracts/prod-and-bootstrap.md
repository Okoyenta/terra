# Contract: prod stack, bootstrap, docs and handover

## PR 1 — bootstrap

| File | Change |
|---|---|
| `bootstrap/variables.tf` | `pons_secret_names` default gains `"pons-mysql-admin"` |
| `modules/server-identity/main.tf` | Statement becomes `Allow dynamic-group <env>-servers to read secret-bundles in compartment <path> where target.secret.name = 'server-*'` |
| `modules/server-identity/tests/*` (or `bootstrap/tests/invariants.tftest.hcl`) | Asserts the `server-*` condition, and that `pons-mysql-admin` is in pons's statement |
| `modules/server-identity/README.md` | Regenerated |

**Plan expectation**: 0 to add, the policies changed in place, 0 to destroy.

**Proof** (in `docs/proofs/0006-prod-mysql.md`, part 1):
1. A uat run from `main` after the bootstrap apply shows the uat server read
   `server-uat-tunnel-token` and connected.
2. pons's statement lists the new name.

## PR 2 — prod

| File | Change |
|---|---|
| `modules/mysql/{main,alarm,variables,outputs,versions}.tf`, `README.md`, `tests/mysql.tftest.hcl` | New ([mysql-module.md](./mysql-module.md)) |
| `stacks/prod/mysql.tf` | `module "mysql"` wiring: data subnet id and CIDR, `nsg_ids["mysql"]`, `local.availability_domains[0]`, `local.vault`, `module.alerts.topic_id`, `var.alert_email`, `var.mysql_maintenance_window_start`, `local.tags` |
| `stacks/prod/variables.tf` | `mysql_maintenance_window_start` (string, default `"sun 05:00"`, validated) |
| `stacks/prod/outputs.tf` | `mysql_endpoint`, `mysql_admin_secret_id`, `mysql_id` |
| `stacks/prod/versions.tf` | The `random` comment now names `modules/mysql` too; same pin |
| `stacks/prod/tests/prod.tftest.hcl` | Asserts the wiring: data subnet, `mysql` NSG only, the `prod-alerts` destination, `.20`, the default window, the outputs present and none sensitive-valued |
| `stacks/prod/README.md` | Regenerated |
| `.trivy/checks/mysql_protected.rego`, `.trivy/fixtures/mysql-unprotected/main.tf` | TERRA-OCI-009 |
| `docs/runbook.md` | New entries: `mysql-storage`, `mysql-admin-rotate`, `mysql-maintenance`, `mysql-unreachable` |
| `docs/proofs/0006-prod-mysql.md` | Proof template; filled in by the owner after apply |
| `terra Infrastructure Repository Build Guide.md` | Accounts item 4, the credentials table row, the Secrets paragraph, the mysql module row, the handover table (`mysql_endpoint`, `mysql_admin_secret_id`), and the build-order item 7 "Done when" |
| `CLAUDE.md` | Current state: spec 006 in code, owner steps |

**Plan expectation**: `4 to add, 0 to change, 0 to destroy`. The `allow-destroy` guard passes,
because nothing is destroyed or replaced.

**Apply**: `apply.yml`, root `prod`, counts `4/0/0`. Creation takes about 15–30 minutes, inside the
job's 90-minute timeout.

## Handover to pons (linked pons changes)

| terra gives | pons does |
|---|---|
| `mysql_endpoint` output | Sets the database host and port in group vars for apps, Keycloak and Kill Bill |
| `mysql_admin_secret_id` and the `pons-mysql-admin` read right | Reads the admin credential with its own key, then creates prod and staging databases and users |
| `mysql_id` | Points `mysqld_exporter` at the system |
| Runbook `mysql-admin-rotate` | Adds the rotation playbook: log in with the PREVIOUS secret version, `ALTER USER dbadmin` to CURRENT |

## Runbook entries (required content)

- **`mysql-storage`** (WARNING): what grew (schema sizes through pons), clean-up options, and the
  ADR path to a paid shape. The free system cannot grow.
- **`mysql-admin-rotate`**: the two-step rotation (R7), and that no person reads either value.
  Until pons's playbook exists, rotation is unavailable.
- **`mysql-maintenance`**: the window `sun 05:00` UTC (06:00 Lagos, Saturday night in the US), how
  to change it (one-line PR to `mysql_maintenance_window_start`), and that `maintenance` and
  `backup_policy` must change in separate PRs.
- **`mysql-unreachable`**: check the `mysql` and `db-client` NSGs and the system state, run the
  greeting check from `app`, and look at the provider's work requests.
