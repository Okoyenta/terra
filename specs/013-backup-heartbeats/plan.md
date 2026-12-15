# Implementation Plan: Backup Heartbeats — outside checks that notice when a backup job stops

**Branch**: `013-backup-heartbeats` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/013-backup-heartbeats/spec.md`

## Summary

Six more Better Stack heartbeats in prod, built with spec 009's `modules/heartbeat`:

- `stacks/prod/backup-heartbeats.tf` holds a map of the six checks and one `for_each` module call.
  Each check has its own period and grace (R2), severity and secret (R5, R6), and is paused unless
  its own key in `backup_heartbeats_enabled` is `true` (R4).
- Each address goes to `prod-vault` as its own `pons-betterstack-*` secret; the only output is
  `backup_heartbeat_secret_ids`, a map of secret ids. Its precondition fails the plan if heartbeats
  exceed the free 10 (R8).
- The module gains one validation (alert after under a year, R1). Runbook entry `backup-silent`;
  pons contract `docs/pons/backup-heartbeats.md`.

PRs: 1 bootstrap (pons may read the six names), 2 prod (six paused checks), then one switch-on per
job as pons's jobs start. Cost: 0 USD. 7 of 10 free heartbeats used.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL.

**Primary Dependencies**: `BetterStackHQ/better-uptime ~> 0.22` and `oracle/oci ~> 9.15`, already
pinned in prod; no lock file change.

**Storage**: `oci` backend, key `stacks/prod/terraform.tfstate`; bootstrap's own store for PR 1.

**Testing**:
- `terraform test`, plan only, with mocks: additions to `modules/heartbeat/tests/heartbeat.tftest.hcl`
  (the new bound), `stacks/prod/tests/prod.tftest.hcl` (periods, graces, severities, switches,
  outputs, the allowance) and `bootstrap/tests/invariants.tftest.hcl` (pons names the six).
- `scripts/tests/heartbeat-address.test.sh` (extended, R7) and `scripts/tests/scope-proof-pons.test.sh`
  (compares the secret lists).
- Real proofs in `docs/proofs/0013-backup-heartbeats.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: Better Stack (same team as specs 004 and 009); OCI `ai/prod`, `prod-vault`.

**Project Type**: Infrastructure-as-code: one module changed (a validation), two roots changed.

**Performance Goals**: an email within period + grace plus the service's check delay (minutes);
see [data-model.md](./data-model.md) for each check.

**Constraints**: 0 USD; no address in any output, plan or log (a replacement prints only the retired
one, R7); ≤ 10 heartbeats; all six paused at first apply; no `-target`, no `terraform state`.

**Scale/Scope**: prod +6 heartbeats, +6 secrets, +2 variables, +1 output; bootstrap 1 policy in
place; 1 runbook entry; 1 pons contract; 2 PRs now, up to 6 small switch-on PRs later.

No open NEEDS CLARIFICATION. Two **verify** items with fallbacks: a paused heartbeat records signals
(R9, still open from spec 009), and `/fail` timing (R9, informational). The 31-day period is within
the documented range (R1) and is confirmed at the apply.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Checks, secrets, switches and pons reads are in code. `paused` is explicit, so a hand pause shows in the plan and the weekly `drift.yml` (already plans prod). |
| 2 | Free, cost stated (II) | PASS | 7 of 10 free heartbeats, enforced by a plan-time precondition (R8). Email only. Vault secrets free. **0 USD**. |
| 3 | Zero public exposure (III) | PASS | Nothing inbound; jobs call out through prod's NAT gateway. |
| 4 | Isolation (IV) | PASS | prod only; uat and dev get nothing; `pons-uat-dev` cannot read `prod-vault`. |
| 5 | Modular (V) | PASS | The existing module is reused; the stack only wires it. New variables typed, described, validated (a validated map for switches, research R4; 1–100 for the allowance). README regenerated. |
| 6 | Change safety (VI) | PASS | PR 2 only adds; switch-ons change one resource in place. Rollback is a revert; removing a check needs `allow-destroy`. Not server-level: no uat run. |
| 7 | Secrets, least privilege (VII) | PASS | Each address is a credential in its own vault secret; only ids are output. Only the production pons identity reads them. Rotation via `apply.yml replace` on one key, no code change. |
| 8 | Boundaries (VIII) | PASS | terra rents the checks; the jobs and their signals are pons (contract `docs/pons/backup-heartbeats.md`). |
| 9 | Portability (IX) | PASS | A plain HTTPS address per job; any heartbeat service offers it. |
| 10 | Observable (X) | PASS | The change is alerting. Each check names severity (CRITICAL/WARNING) and runbook `backup-silent`; secrets carry `env`, `role=backup`, `stack`, `managed_by`. |
| 11 | Simplicity (XI) | PASS | Problem: a dead backup job cannot report itself, and in-house monitoring shares `workers` with the jobs. One map, one module call. |

## Project Structure

### Documentation (this feature)

```text
specs/013-backup-heartbeats/
├── spec.md
├── plan.md                    # this file
├── research.md                # R1–R11
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── prod-and-bootstrap.md  # PRs, variables, output, runbook entry
│   └── pons-handover.md       # what pons gets and must do
├── checklists/requirements.md
└── tasks.md                   # /speckit-tasks
```

### Source Code (repository root)

```text
bootstrap/                                   # PR 1
├── variables.tf                             # pons_secret_names += 6
└── tests/invariants.tftest.hcl
scripts/scope-proof.sh                       # PR 1, pons_prod_secrets += 6
specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md   # PR 1, +6 rows

modules/heartbeat/                           # PR 2
├── variables.tf                             # alert_after_seconds < 365 days
├── README.md
└── tests/heartbeat.tftest.hcl
stacks/prod/                                 # PR 2
├── backup-heartbeats.tf (new)               # locals map + module "backup_heartbeat" for_each
├── variables.tf                             # backup_heartbeats_enabled, betterstack_free_heartbeats
├── outputs.tf                               # backup_heartbeat_secret_ids (+ allowance precondition)
├── README.md
└── tests/prod.tftest.hcl
scripts/tests/heartbeat-address.test.sh      # PR 2, whole-module outputs too
docs/runbook.md                              # PR 2, backup-silent
docs/pons/backup-heartbeats.md               # PR 2, new
docs/proofs/0013-backup-heartbeats.md        # PR 2 template; owner fills after applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md   # PR 2

stacks/prod/variables.tf                     # PR 3…, one key true per job
```

**Structure Decision**: two PRs now (bootstrap → prod), then switch-ons. The module change ships
with prod, its only user.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| A replacement plan prints the retired address | The provider does not mark `url` sensitive (spec 009 R2) | No wrapper hides a provider attribute; the printed address dies in that apply. |
| Six secret names in bootstrap | pons may read only names bootstrap lists | A `pons-betterstack-*` pattern would let any future secret with that prefix through unreviewed. |
