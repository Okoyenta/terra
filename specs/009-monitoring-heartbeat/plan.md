# Implementation Plan: Monitoring Heartbeat — an outside check that notices when monitoring goes silent

**Branch**: `009-monitoring-heartbeat` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/009-monitoring-heartbeat/spec.md`

## Summary

The new module **`modules/heartbeat`** creates one Better Stack heartbeat and one vault secret:

- the heartbeat expects a signal every 60 s with 240 s of grace, so it alerts 5 minutes after the
  last signal (research R1). It emails the owner and is paused unless switched on;
- the secret `pons-betterstack-heartbeat` in `prod-vault` holds `{"url"}`, the heartbeat's address.
  The address is never an output (R2).

`stacks/prod/heartbeat.tf` calls the module with `enabled = var.monitoring_heartbeat_enabled`
(default `false`) and outputs only the secret id. The runbook gains `monitoring-silent`.

There are three PRs:
1. bootstrap lets pons read the secret;
2. prod adds the paused heartbeat;
3. later, linked to the pons change that makes Alertmanager send signals, a one-line switch-on.

Cost: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL.

**Primary Dependencies**: `BetterStackHQ/better-uptime ~> 0.22` (`betteruptime_heartbeat`) and
`oracle/oci ~> 9.15` (`oci_vault_secret`). Both are already pinned in prod, so the lock file does not
change.

**Storage**: `oci` backend, key `stacks/prod/terraform.tfstate`; bootstrap's own store for PR 1.

**Testing**:
- `terraform test`, plan only, with mocks:
  - new `modules/heartbeat/tests/heartbeat.tftest.hcl`;
  - additions to `stacks/prod/tests/prod.tftest.hcl` and `bootstrap/tests/invariants.tftest.hcl`.
- The real proofs go in `docs/proofs/0009-monitoring-heartbeat.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: Better Stack (team already used by prod's site monitors); OCI `ai/prod`
compartment, `prod-vault`; GitHub-hosted runners.

**Project Type**: Infrastructure-as-code repository: one new module, two roots changed.

**Performance Goals**:
- The owner is emailed within 6 minutes of the last signal: 300 s plus the service's delay.
- The apply takes seconds.

**Constraints**:
- 0 USD.
- The live address never appears in an output, a plan or a log.
- No `-target` and no `terraform state` commands.
- Paused until PR 3.

**Scale/Scope**:
- prod: +1 heartbeat, +1 vault secret, +1 variable, +1 output.
- bootstrap: 1 policy updated in place.
- 1 runbook entry and 3 PRs.

There are no open NEEDS CLARIFICATION items. Two provider details are marked **verify** in
research.md, each with a fallback: whether signals to a paused heartbeat are recorded (R3), and
whether the existing token covers heartbeats (R8).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | The heartbeat, the secret and the pons read are in code. `paused` is set explicitly, so a hand pause shows in the plan and in the weekly `drift.yml`, which already plans prod. |
| 2 | Free, cost stated (II) | PASS | Free plan, 1 of 10 heartbeats. Email only; SMS, call and push are explicitly off. A vault secret is free. **0 USD**. |
| 3 | Zero public exposure (III) | PASS | No inbound path: `workers` makes an outbound call through the existing NAT gateway. No status page (FR-014). |
| 4 | Isolation (IV) | PASS | prod only; nothing reads prod's state; uat and dev are unchanged. |
| 5 | Modular (V) | PASS | `modules/heartbeat` has one job and configures no provider. Its inputs are typed, described and validated (period ≥ 30, alert after > period, `pons-*` name, tags). It has a terraform-docs README. |
| 6 | Change safety (VI) | PASS | PR 2 only adds resources, and PR 3 changes one in place. Rollback is a revert; destroying the heartbeat needs `allow-destroy` on a prod plan. No server-level change, so no uat run. |
| 7 | Secrets, least privilege (VII) | PASS | The address is treated as a credential: it is only in the vault, with only its id output (R2). Only pons may read it; servers read only `server-*`. No new credential: the Better Stack token comes from spec 004. Rotation goes through `apply.yml replace` (R6). |
| 8 | Boundaries (VIII) | PASS | terra rents the heartbeat. Alertmanager's watchdog route is pons's work. The handover is the vault secret plus an output with its id. |
| 9 | Portability (IX) | PASS | The heartbeat is a plain HTTPS URL, which any heartbeat service offers. |
| 10 | Observable (X) | PASS | This change *is* the Alertmanager heartbeat X requires, created before the monitoring stack exists. It is CRITICAL with runbook `monitoring-silent`, and its name carries the tag marker. The secret carries `env`, `role=monitoring`, `stack`, `managed_by`. |
| 11 | Simplicity (XI) | PASS | One heartbeat and one secret. The status page is deferred. The problem it solves is that a dead monitoring stack raises no alert. |

**Guide deviations, following the spec and constitution**:
- The guide has a 5-minute grace (alert at 6 minutes). This plan uses period 60 s plus grace 240 s,
  so the alert comes 5 minutes after the last signal, as the spec says (R1).
- The guide makes the URL a sensitive output. Here it is a vault secret, and only the secret id is an
  output (constitution VIII).
- The status page is out of scope.

The guide is updated in PR 2.

## Project Structure

### Documentation (this feature)

```text
specs/009-monitoring-heartbeat/
├── spec.md
├── plan.md                         # this file
├── research.md                     # R1–R10
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── heartbeat-module.md         # module inputs, outputs, guarantees
│   └── prod-and-bootstrap.md       # PR 1–3, handover, runbook entry
├── checklists/requirements.md
└── tasks.md                        # /speckit-tasks
```

### Source Code (repository root)

```text
bootstrap/                          # PR 1
├── variables.tf                    # pons_secret_names += pons-betterstack-heartbeat
└── tests/invariants.tftest.hcl
specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md   # PR 1, new row

modules/heartbeat/                  # PR 2, new
├── main.tf                         # betteruptime_heartbeat, oci_vault_secret
├── variables.tf  outputs.tf  versions.tf  README.md
└── tests/heartbeat.tftest.hcl
stacks/prod/                        # PR 2
├── heartbeat.tf (new)  variables.tf  outputs.tf  README.md
└── tests/prod.tftest.hcl
docs/runbook.md                     # PR 2, monitoring-silent
docs/proofs/0009-monitoring-heartbeat.md   # owner, after the applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md                  # PR 2

stacks/prod/variables.tf (or tfvars) # PR 3, monitoring_heartbeat_enabled = true
```

**Structure Decision**: three PRs, one root each, in the order bootstrap → prod → prod switch-on
(R9). The module ships with prod, the root that uses it.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| A plan that replaces the heartbeat prints the old address | The provider does not mark `url` sensitive (R2) | No wrapper can hide a provider attribute. The printed address is the one that apply retires. |
| A bootstrap PR for a one-name change | Bootstrap owns every right, and pons may read only the names it lists | Letting pons read every `pons-*` secret by pattern would widen it beyond what it needs. |
