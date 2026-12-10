# Implementation Plan: Stopped-by-default dev server for coding tools and agents

**Branch**: `010-dev-server` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/010-dev-server/spec.md`

## Summary

A new `stacks/dev` root builds one Arm server (`dev-dev`, 1 core, 6 GB, 50 GB) in its own network
(10.30.0.0/16, own NAT gateway, no peering). It uses prod's `network`, `server`, `tunnel`, `access`
and `alert-topic` modules unchanged, so this feature changes no module and needs no uat run.

- **Access**: one tunnel with `ssh-dev` (owner and the pons `dev-ci` token) and
  `code.appliedintelligent.com` (owner only), both behind Cloudflare Access. The tunnel and token
  live in the dev stack, applied from `main` like prod (R5).
- **Running state**: never in configuration. The instance's `state` stays unset, so plans and drift
  ignore it (R1). The first apply lets the first boot finish, then stops the server (R2).
- **Buttons**: `dev.yml` starts or stops the server with the `dev-operator` credential, from `main`,
  and stops it every night at 22:00 UTC (R4).
- **Quiet stops**: the same script sets an OCI alarm suppression on `dev-dev-down` before a stop and
  replaces it with a 15-minute one on start. A deliberate stop raises nothing; a crash while running
  still raises `down` on `dev-alerts` (R3).
- **Proofs**: after apply, connection attempts from dev to prod and to the prod address range fail,
  and dev's identity cannot read prod or uat secrets (R10).

Three PRs (R13): bootstrap rights, then global's hostname acceptance, then the dev stack and
workflows.

Cost: **0 USD** within the 4-core, 24 GB and 200 GB allowance (clarification Q2): prod 2/12/150,
dev 1/6/50, a uat run 1/6 (each uat run adds about 0.009 USD of disk). **Expected monthly cost**:
0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash
(`dev-power.sh`, `dev-first-boot.sh`, tests); GitHub Actions YAML

**Primary Dependencies**: `oracle/oci ~> 9.15`; `cloudflare/cloudflare ~> 5.30`;
`hashicorp/random ~> 3.9` (inside `modules/tunnel` and `modules/access`); OCI CLI on the runner;
Cloudflare API (tunnel status) in `apply.yml`

**Storage**: state `terraform-state`, key `stacks/dev/terraform.tfstate`; dev vault secrets
`server-dev-tunnel-token` and `pons-access-ci`

**Testing**: `terraform test` with mocks (`stacks/dev`, `stacks/global`, `bootstrap`) through
`scripts/run-tests.sh`; `scripts/tests/dev-power.test.sh` (stub `oci`); scope proof for
`dev-operator`; real checks per quickstart.md into `docs/proofs/0010-dev-server.md`

**Target Platform**: OCI eu-frankfurt-1, compartment `ai/dev`; Cloudflare zone
appliedintelligent.com; GitHub-hosted runners, environments `everyday-plan`, `everyday-apply`,
`dev-operator`

**Project Type**: Infrastructure-as-code repository (new stack, one new workflow, two scripts,
changes to bootstrap, global and three workflows)

**Performance Goals**: start button to coding session under 5 minutes (SC-001); nightly stop at
22:00 UTC plus GitHub's schedule delay (SC-003)

**Constraints**: no module change; no `state` in configuration; `dev-operator` the only credential
in `dev.yml`; no public IP, no inbound internet rule, no peering; no `-target`, `-lock=false` or
`terraform state`; cap 1 core, 6 GB, 50 GB

**Scale/Scope**: about 30 resources in dev; 3 bootstrap statements; 1 global line pair; 1 new
workflow, 4 workflow edits; 2 scripts and 1 script test; 3 runbook entries; 3 PRs

No open NEEDS CLARIFICATION. Provider and IAM details to confirm are marked **verify** in
research.md (R1, R3, R5 port), each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with the two exceptions recorded in Complexity Tracking.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS with recorded exception | Every resource in code. The running state is the constitution's named exemption (principle I, last bullet): ignored by configuration (R1), changed only by `dev.yml` and its nightly run. Alarm suppressions are operational objects that follow the running state, created and removed only by `dev-power.sh` (R3). `drift.yml` gains dev. Exception: alarm suppressions on `dev-dev-down` (Complexity Tracking row 1). |
| 2 | A1, free limits, cost (II) | PASS | A1, 1 core, 6 GB, 50 GB, capped by validation (R8). Cost 0 USD stated in spec and PR. Prod's free-limit guard unchanged. Budget unchanged. |
| 3 | Zero public exposure (III) | PASS | Server module: no public IP, IMDS v1 off. Network module: no internet gateway, no inbound rule, own NAT, service gateway, closed bastion. SSH and T3 Code only through the dev tunnel behind Access. |
| 4 | Isolation (IV) | PASS | Own VCN, own compartment, no peering; joins `internal` only, never `db-client`. Reads only global's state; nothing reads dev. Server identity reads only `server-*` in `ai:dev`. Proved by real attempts (quickstart 6). |
| 5 | Modular (V) | PASS | Stack wires five existing modules unchanged; `servers` map is the one place to resize; variables typed, described, validated. Stack README generated. |
| 6 | Change safety (VI) | PASS | dev applied only from `main` in CI with `everyday-apply` after the owner's go-ahead (no reviewer on the environment: Active Exception VI). No prod destroy or replace. No server-level path changes, so no uat run; a fallback module change (R1, R3) would get its own uat run. |
| 7 | Secrets, least privilege (VII) | PASS with recorded exception | Tunnel token and `dev-ci` token only in the dev vault, outputs give ids. `dev-operator` gains only alarm read and suppression in `ai:dev`; still no change, delete, secret or state right. pons gains one named dev secret. Exception: `dev-operator` also silences the dev down alarm (Complexity Tracking row 2). |
| 8 | Boundaries (VIII) | PASS | cloud-init unchanged. T3 Code and agent tools are pons's `dev` role; terra routes the hostname to a port agreed with pons. |
| 9 | Portability (IX) | PASS | Nothing new vendor-specific beyond OCI alarm suppressions used operationally. |
| 10 | Observable (X) | PASS | Down, CPU, memory alarms from the module, to `dev-alerts`, with runbook entries; token expiry alert from the access module. The tunnel's down alert is off on purpose (FR-016), as uat. `code` and `ssh-dev` are not public, so no outside monitor. `dev.yml` failures notify the owner. |
| 11 | Simplicity (XI) | PASS | One server, existing modules, one workflow. Problem named: a coding server for agents with no path to production. |

**Guide deviations**, following the constitution and the clarifications:

- Disk is 50 GB, not 47.
- dev has its own NAT gateway, not one "decided in the dev brief".
- dev costs 0 USD, not "about $14 a month if always on".

The build guide is updated in PR 3.

## Project Structure

### Documentation (this feature)

```text
specs/010-dev-server/
├── plan.md              # This file
├── research.md          # Phase 0: R1–R13 and the verify list
├── data-model.md        # Phase 1: servers list, resources, outputs, rights, running state
├── quickstart.md        # Phase 1: offline checks and real runs
├── contracts/
│   ├── dev-power.md           # dev.yml, dev-power.sh, apply/plan/drift changes
│   └── stacks-and-modules.md  # stacks/dev, global, bootstrap
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
bootstrap/
├── identities.tf                     # PR 1: dev-operator alarms + suppression; pons dev secret
└── tests/invariants.tftest.hcl       # PR 1
stacks/global/
├── domain_appliedintelligent_com.tf  # PR 2: ssh-dev, code owned by dev
└── tests/global.tftest.hcl           # PR 2
stacks/dev/                           # PR 3
├── backend.tf  providers.tf  versions.tf  .terraform.lock.hcl
├── main.tf  servers.tf  variables.tf  outputs.tf
├── keys/*.pub
├── README.md
└── tests/dev.tftest.hcl
scripts/
├── dev-power.sh  dev-first-boot.sh   # PR 3
├── changed-roots.sh                  # PR 3 if it lists roots explicitly
├── scope-proof.sh                    # PR 1: dev-operator cases
└── tests/dev-power.test.sh
.github/workflows/
├── dev.yml                           # PR 3: buttons + 22:00 UTC stop
├── apply.yml  plan.yml  drift.yml  lock-providers.yml
docs/runbook.md                       # dev-power, dev-power-failed, dev-down
docs/proofs/0010-dev-server.md
specs/001-bootstrap-change-pipeline/  # rights table
terra Infrastructure Repository Build Guide.md  CLAUDE.md
```

**Structure Decision**: a new root `stacks/dev` beside `global`, `prod` and `uat`, wiring existing
modules only; power control is a workflow and a script, not Terraform.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because | Ends when |
|-----------|------------|-------------------------------------|-----------|
| Alarm suppressions exist outside Terraform | A deliberate stop must not raise `down` (FR-016), and the running state they follow is itself outside configuration (constitution I) | Disabling the alarm from the workflow would be drift; dropping `down` for dev loses crash detection; changing the module's query needs a module change and a uat run, and misses a hung OS | dev becomes always-on, or dev's down alarm moves to a signal that is silent when stopped (research R3 fallback b); then the suppressions and the script's alarm calls are removed |
| `dev-operator` gains `manage alarms` in `ai:dev` minus create, delete and move (spec 001 FR-014 said start and stop only; suppressions need `ALARM_UPDATE` and Monitoring has no per-alarm condition, research R3) | Setting the suppression must happen in the same run, with the same credential, as the stop | A second credential in `dev.yml` widens what that workflow holds; spec 001's contract is amended in PR 1 | the same trigger; then bootstrap removes `read alarms` and the suppression grant |
