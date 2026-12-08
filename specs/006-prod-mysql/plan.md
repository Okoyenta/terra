# Implementation Plan: Prod Main Database — free managed MySQL in the data network

**Branch**: `006-prod-mysql` | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/006-prod-mysql/spec.md`

## Summary

A new module, **`modules/mysql`**, creates four things:

- one MySQL HeatWave free system (`MySQL.Free`, 50 GB, standalone);
- a generated admin password;
- the vault secret `pons-mysql-admin`;
- a 70% storage alarm on `prod-alerts`.

`stacks/prod/mysql.tf` places the system in the data subnet:

- at the fixed address `10.10.2.20`;
- with the `mysql` NSG only, which admits TCP 3306 from `db-client`, that is `app` and `workers`;
- with deletion protection, a required final backup and retained backups;
- with the weekly maintenance window `sun 05:00` UTC.

The lifecycle ignores `mysql_version`, `configuration_id`, `admin_password` and
`availability_domain`, so Oracle's upgrades never show as a change. The provider cannot update the
password in place (research R7), so rotation is a vault-secret replacement followed by a pons
playbook. A new trivy check, TERRA-OCI-009, guards what `terraform test` cannot see.

There are two PRs:

1. **bootstrap**: pons may read `pons-mysql-admin`, and servers are narrowed to reading
   `server-*` secrets only. Today they can read every secret in their compartment.
2. **prod**: the module, its wiring, outputs, tests, the check, runbook entries and doc updates.

Cost: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Rego for trivy; Bash
for the proofs.

**Primary Dependencies**: `oracle/oci ~> 9.15` (`oci_mysql_mysql_db_system`,
`oci_vault_secret`, `oci_monitoring_alarm`); `hashicorp/random ~> 3.9` (`random_password`). Both
are already pinned in `stacks/prod/versions.tf`, so there is no new provider and no lock-file change.

**Storage**: `oci` backend, key `stacks/prod/terraform.tfstate`; bootstrap's own store. The new
secret goes to `prod-vault`.

**Testing**:
- `terraform test`, plan only, with mocks: `modules/mysql/tests/mysql.tftest.hcl`, additions to
  `stacks/prod/tests/prod.tftest.hcl`, and the server-identity and bootstrap tests.
- trivy custom check TERRA-OCI-009 with its fixture.
- Real proofs in `docs/proofs/0006-prod-mysql.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: OCI eu-frankfurt-1 (the home region), compartment `ai/prod`; GitHub-hosted
runners.

**Project Type**: Infrastructure-as-code repository: one new module, one changed module, two roots
changed, one trivy check.

**Performance Goals**:
- Creation within the 90-minute apply job (typically 15–30 minutes).
- The alarm notifies within 5 minutes of storage passing 70% (pending `PT5M`).
- The connection check answers in under 5 seconds.

**Constraints**:
- 0 USD; one free system per tenancy.
- No public address, no inbound rule from any address range.
- The password never in plans, PR comments, outputs or logs.
- No `mysql_version`, no `-target`, no `terraform state`, no hard-coded OCIDs.

**Scale/Scope**:
- prod: +4 resources and +3 outputs.
- bootstrap: policies changed in place.
- 4 runbook entries and 1 trivy check.
- 2 PRs.

There are no open NEEDS CLARIFICATION items. Provider details still to confirm at the first plan
or apply are marked **verify** in research.md (R2, R4, R5, R7, R8, R9, R10), each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with the
items recorded under Complexity Tracking.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | The DB system, password, secret and alarm are all in code. If a free system already exists, it is adopted with an `import` block, never left unmanaged. Provider upgrades are ignored fields, not drift. Proofs only read. |
| 2 | Free, cost stated (II) | PASS | `MySQL.Free`, 50 GB fixed, auto-expand off. Backups at the free system's retention. One vault secret and one alarm. **0 USD**. Retained backups after a deliberate delete would be stated in that `allow-destroy` PR. |
| 3 | Zero public exposure (III) | PASS | Private data subnet, no public address. The only ingress is 3306 from `db-client` (the spec 003 rule, unchanged). The VCN still has no internet gateway, DRG or peering (TERRA-OCI-003/005). |
| 4 | Isolation (IV) | PASS | No new path between VCNs. A uat proof shows the timeout. dev is proved structurally now and live in its own brief. Nothing reads prod's state; pons gets outputs and the secret. |
| 5 | Modular (V) | PASS | `modules/mysql` does one job and configures no provider. Every input is typed, described and validated (window, address, threshold, NSG count). terraform-docs README. The stack only wires it. |
| 6 | Change safety (VI) | PASS | Deletion protection on, final backup required. `ignore_changes` on version, configuration, password and AD. The `allow-destroy` guard is unchanged and covers the system. Applies go through count-checked `apply.yml` (with its recorded exception). Rollback for PR 2 is a revert with `allow-destroy`, possible only before data exists; after that, protection blocks it, as intended. Rollback for PR 1 is a revert. The server-identity change is proved by a uat run. |
| 7 | Secrets, least privilege (VII) | PASS, see Complexity Tracking | The password is generated, sensitive, stored only in the vault and in state, and is never an input, tfvars value, GitHub secret or output. pons reads it by name. Servers are **narrowed** to `server-*` secrets, which closes an existing over-grant. Rotation needs no code change (R7). |
| 8 | Boundaries (VIII) | PASS | terra creates only the admin account. Databases, users, grants and the in-database password change belong to pons. Handover is by outputs and the vault secret. |
| 9 | Portability (IX) | PASS | Standard MySQL protocol. No HeatWave cluster, lakehouse, REST or read endpoint, enforced by TERRA-OCI-009. |
| 10 | Observable (X) | PASS | The storage alarm is in the same change: WARNING, `prod-alerts`, runbook `mysql-storage`. Oracle maintenance notices go to the owner (R10). Tags on all three OCI resources. |
| 11 | Simplicity (XI) | PASS | One module, one free system, maintenance defaults kept. The problem solved is giving the apps, Keycloak and Kill Bill one main database at no cost and with no exposure. |

**Guide deviations, following the spec and constitution**:
- The admin password is generated and kept in the vault, where the guide had a password manager
  and a GitHub secret.
- The password is in `ignore_changes`, because the provider cannot update it in place.
- The guide's `monitoring` module is not used: the alarm lives in `modules/mysql`.

The guide is updated in PR 2.

## Project Structure

### Documentation (this feature)

```text
specs/006-prod-mysql/
├── spec.md
├── plan.md                         # this file
├── research.md                     # R1–R12
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── mysql-module.md             # module inputs, outputs, guarantees, TERRA-OCI-009
│   └── prod-and-bootstrap.md       # PR 1, PR 2, handover, runbook
├── checklists/requirements.md
└── tasks.md                        # /speckit-tasks
```

### Source Code (repository root)

```text
bootstrap/                          # PR 1
├── variables.tf                    # pons_secret_names += pons-mysql-admin
└── tests/invariants.tftest.hcl     # asserts the new name and the server-* condition
modules/server-identity/            # PR 1: read secret-bundles … where target.secret.name = 'server-*'
├── main.tf  README.md  tests/

modules/mysql/                      # PR 2, new
├── main.tf                         # random_password, DB system, vault secret
├── alarm.tf                        # storage alarm
├── variables.tf  outputs.tf  versions.tf  README.md
└── tests/mysql.tftest.hcl
stacks/prod/                        # PR 2
├── mysql.tf (new)  variables.tf  outputs.tf  versions.tf  README.md
└── tests/prod.tftest.hcl
.trivy/checks/mysql_protected.rego  # TERRA-OCI-009
.trivy/fixtures/mysql-unprotected/main.tf
docs/runbook.md                     # mysql-storage, mysql-admin-rotate, mysql-maintenance, mysql-unreachable
docs/proofs/0006-prod-mysql.md      # owner, after the applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md
```

**Structure Decision**: two PRs, one root each, in the order bootstrap → prod (research R12). The
`server-identity` module change ships with bootstrap, the root that uses it.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| `admin_password` in `ignore_changes`, with a two-step rotation that needs a pons playbook | The provider marks `admin_password` as not updatable, so a Terraform-driven change would rebuild the database (R7) | Letting Terraform change it loses the data. A `keepers` counter is a code change (constitution VII). Until pons ships the playbook, rotation is unavailable; recorded in runbook `mysql-admin-rotate` and in the linked pons work. |
| terra's own CI credentials can read `pons-mysql-admin` | They create it, and the state they hold contains it anyway (constitution VII accepts secrets in private state) | Removing `secret-family` from them would stop terra writing any prod secret. SC-005's "other identities" means people, uat, dev and servers (R8). |
| The server secret-rule change is proved by a uat run after merge and apply, not before merge (constitution VI) | Bootstrap applies only from `main`, so no uat run from a PR branch can exercise a changed bootstrap policy. VI's list of server-level changes (network, firewall, image, cloud-init, server module) does not name IAM, but this change affects what servers read at first boot, so it is proved at the first opportunity (T010). | Not doing it would leave servers able to read the admin password. Rollback is reverting PR 1 and re-applying bootstrap. Running servers are unaffected, because they read their tokens only at first boot. |
| Narrowing the servers' secret rule (a bootstrap change not named in the original brief) | Without it, `app` and `workers` could read the admin password, against FR-015. It also closes their current read of the media and R2 keys | Naming each secret per role would need a bootstrap change for every new server, against constitution V. The `server-*` wildcard is the fallback only if OCI refuses it (R8 verify). |
