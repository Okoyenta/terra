# Implementation Plan: Throwaway uat environment for testing server-level changes

**Branch**: `005-uat-environment` | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/005-uat-environment/spec.md`

## Summary

A uat environment the owner creates or destroys from any branch with one button. It is built only
from prod's `network` and `server` modules, in its own VCN (10.20.0.0/16) with its own NAT
gateway, and it runs with the uat credential and the uat state store alone.

The uat stack holds no Cloudflare provider. Everything about uat that must outlive a run lives in
`stacks/global/uat.tf` and is applied from `main` (clarification Q2, research R1):

- the uat tunnel, `ssh-uat` and its Access application;
- the `uat-ci` service token;
- the `uat-alerts` topic.

Its two tokens sit in the uat vault.

An hourly reaper destroys any uat older than 3 hours. It judges age from OCI's own creation time,
which a branch cannot rewrite (R6). Destroy runs the commit that created the uat (R8).

A commit status `uat-tested` marks server-level pull requests that still need a uat run (R10).

Three PRs, in order (R14):

1. bootstrap: rights. The everyday credential gets into `ai/uat` for global's pieces. The uat
   credential is narrowed from `all-resources` to what a run uses. pons may read the uat
   `pons-access-ci`.
2. global: `uat.tf`, the tunnel module's `alert_on_down` switch, and the DNS guard accepting
   `ssh-uat`.
3. uat: the stack, `uat.yml`, `uat-reaper.yml`, the `plan.yml` environment, the `uat-required`
   check, scripts and tests, runbook entries, and removal of the constitution exception.

Cost: under 1 cent per 3-hour run on the 4-core, 24 GB allowance, and about 0.07 USD on the strict
reading. Nothing is billed between runs. Expected monthly cost, at about 10 runs: under 0.10 USD,
or about 0.66 USD on the strict reading.

Prerequisite outside the repo: the tenancy's NAT gateway limit raised to 3.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash (workflows,
`uat-age.sh`, `server-level.sh`); GitHub Actions YAML

**Primary Dependencies**:
- `oracle/oci ~> 9.15` (all three roots);
- `cloudflare/cloudflare ~> 5.30` and `hashicorp/random ~> 3.9` (global, now that it calls
  `modules/tunnel` and `modules/access`);
- `hashicorp/time` (new; `~> 0.13`, uat only, for `created_at`). Lock files are regenerated for
  `linux_arm64` and `linux_amd64` with `lock-providers.yml`.
- OCI CLI on the runner for the guard, age and orphan listing.

**Storage**:
- uat: `terraform-state-uat`, key `stacks/uat/terraform.tfstate`.
- global: unchanged key.
- uat vault (bootstrap): `server-uat-tunnel-token` and `pons-access-ci`, both written by global.

**Testing**:
- `terraform test` (mocks, plan only) for `stacks/uat`, `stacks/global`, `modules/tunnel` and
  `bootstrap`, through `scripts/run-tests.sh`.
- Bash table tests for `uat-age.sh` and `server-level.sh`.
- The scope proof gains uat cases.
- Real runs per quickstart.md, recorded in `docs/proofs/0005-uat-environment.md`.

**Target Platform**: OCI eu-frankfurt-1 (3 ADs), compartment `ai/uat`; Cloudflare account and
zone appliedintelligent.com; GitHub-hosted runners, environment `uat`

**Project Type**: Infrastructure-as-code repository (new stack, two workflows, changes to global,
bootstrap, one module, CI)

**Performance Goals**:
- Button to SSH in under 15 minutes (SC-001).
- Reaper runs hourly, so a uat lives at most 3 h plus about 1 h plus GitHub's schedule delay.
- Create plan under 5 minutes.

**Constraints**:
- No Cloudflare or prod credential in any uat run.
- No `terraform_remote_state` in uat.
- No public IP, no inbound internet rule, no peering.
- No `-target`, `-lock=false` or `terraform state` subcommands.
- At most 1 core, 6 GB and 100 GB per run (cost cap).

**Scale/Scope**:
- About 20 OCI resources per run.
- 10 permanent Cloudflare and OCI objects in global.
- 4 policy changes.
- 2 workflows, 1 new check job, 2 scripts with tests, 4 runbook entries.
- 3 PRs.

There are no open NEEDS CLARIFICATION items. Provider and IAM details still to be confirmed are
marked **verify** in research.md, each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with the
exceptions recorded below.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Every uat run resource and every permanent piece is in code; rights in bootstrap. The NAT limit request is an account setting, not a resource, recorded in the runbook. A failed destroy's leftovers are found by listing `ai/uat` and reported as orphans (R8), not left silently. The weekly drift check covers global's uat pieces; uat itself is exempt from drift by design (it should not exist most of the time). |
| 2 | A1, free limits, cost (II) | PASS | `VM.Standard.A1.Flex`, 1 core, 6 GB, 50 GB; cost cap validated (R5). Cost stated in spec and PR: under 1 cent per run on the 4-core, 24 GB allowance (50 GB of disk over 200 GB once dev exists), about 0.07 USD on the strict reading. NAT gateways, tunnel, Access, topic and alarms are free. prod's free-limit guard is unchanged. |
| 3 | Zero public exposure (III) | PASS | Same server module: no public IP, legacy IMDS off. Same network module: no internet gateway, emptied default list, no inbound internet rule, own NAT for egress, service gateway for Oracle. SSH only via the uat tunnel behind Access (`uat-people`, `uat-ci`). Bastion closed. |
| 4 | Isolation (IV) | PASS | Own VCN, own compartment, no peering. uat reads no state. The uat credential is confined to `ai/uat` and `terraform-state-uat` and narrowed further (R3). global writes into `ai/uat` (higher trust to lower), and nothing reads from uat. uat has no path to MySQL or prod servers; proved by real attempts (quickstart 5–7). |
| 5 | Modular (V) | PASS | uat wires `network` and `server` unchanged; global wires `tunnel`, `access` and `alert-topic`. One module change (`alert_on_down`, typed, default keeps prod). `servers` map validated. READMEs regenerated. |
| 6 | Change safety (VI) | PASS with recorded exception | uat applies from the button with the uat credential, per the constitution. Saved plans only; capacity retry as prod. No prod destroy or replace; the bootstrap rights change and global additions are additive except the `terraform-uat` narrowing (a policy statement replacement, rollback by revert). This feature removes the Active Exception "VI: uat test". **Exception**: PR plans of `uat` use the write credential `terraform-uat` (R9). |
| 7 | Secrets, least privilege (VII) | PASS | No secret in uat runs, code or outputs. Tokens only in the uat vault and global's state. The uat credential can no longer read secret bundles or delete the vault (R3). A separate `uat-ci` token opens only `ssh-uat`. pons gets one named secret. Residual risk recorded in R3: branch code on the uat server can read the two uat tokens, each opening only `ssh-uat`. |
| 8 | Boundaries (VIII) | PASS | The boot step is the server module's (vault read, `cloudflared`). pons is handed tags, outputs and a secret id. The pons run is pons's. |
| 9 | Portability (IX) | PASS | Nothing new vendor-specific. |
| 10 | Observable (X) | PASS | uat server alarms as prod, to `uat-alerts`. Token expiry alert for `uat-ci`. Reaper and destroy failures notify the owner. The uat tunnel's down alert is disabled on purpose (FR-013), recorded in code. Runbook entries added. Tags `env`, `role`, `stack`, `managed_by`, `created_at`. |
| 11 | Simplicity (XI) | PASS | One server, existing modules, no new stack beyond `uat`, the permanent pieces folded into global. Problem named: server-level changes reach prod untested. |

**Guide deviations, following the constitution and the clarifications**:
- uat has a tunnel (constitution III), and it is permanent, in global.
- Age comes from OCI's creation time, not only the `created_at` tag.
- uat has its own NAT gateway (limit 3), not "decided later".
- Disk is 50 GB, not 47.
- `uat.yml` lists the handover; it does not trigger pons's workflow (spec).

The build guide is updated in PR 3.

## Project Structure

### Documentation (this feature)

```text
specs/005-uat-environment/
├── plan.md              # This file
├── research.md          # Phase 0: R1–R14 and the verify list
├── data-model.md        # Phase 1: resources, inputs, outputs, rights, state transitions
├── quickstart.md        # Phase 1: offline checks and real runs
├── contracts/
│   ├── uat-workflows.md       # uat.yml, uat-reaper.yml, checks/plan changes, age rule
│   └── stacks-and-modules.md  # stacks/uat, global, tunnel module, bootstrap rights
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
bootstrap/
├── identities.tf                  # PR 1: terraform-ci / -plan into ai:uat; terraform-uat narrowed; pons
└── tests/invariants.tftest.hcl    # PR 1: asserts the new and narrowed statements
stacks/global/
├── uat.tf                         # PR 2: uat_access, uat_tunnel, uat_alerts, uat lookups
├── domain_appliedintelligent_com.tf  # PR 2: ssh-uat owned by global:uat_tunnel
├── versions.tf, .terraform.lock.hcl  # PR 2: random provider
├── outputs.tf                     # PR 2: uat ids
└── tests/global.tftest.hcl        # PR 2
modules/tunnel/
├── variables.tf, main.tf          # PR 2: alert_on_down
├── README.md
└── tests/
stacks/uat/                        # PR 3
├── backend.tf  providers.tf  versions.tf  .terraform.lock.hcl
├── main.tf  servers.tf  variables.tf  outputs.tf
├── keys/*.pub
├── README.md
└── tests/uat.tftest.hcl
scripts/
├── uat-age.sh  server-level.sh  server-level-paths.txt   # PR 3
└── tests/uat-age.test.sh  tests/server-level.test.sh
.github/
├── workflows/uat.yml  workflows/uat-reaper.yml           # PR 3
├── workflows/checks.yml (uat-required)  workflows/plan.yml (uat env)
└── pull_request_template.md
docs/runbook.md  docs/proofs/0005-uat-environment.md
.specify/memory/constitution.md   # exception removed
specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md
terra Infrastructure Repository Build Guide.md  CLAUDE.md
```

**Structure Decision**: a new root `stacks/uat` beside `global` and `prod`, reusing modules
unchanged; uat's permanent pieces go in `stacks/global/uat.tf`. No new module.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| PR plans of `uat` run with `terraform-uat`, a write credential (spec 001 FR-026 wants read-only plan credentials) | `terraform-state-uat` is readable only by `terraform-uat`; a uat plan on the PR shows what the button would build | A read-only uat plan identity adds a fourth uat-related identity for no reach reduction: the same credential already runs branch code from the button. Skipping the PR plan breaks constitution VI's "plan for each affected stack". |
| `uat-tested` is a commit status, not a required check | GitHub's free plan has no required checks on private repositories (Active Exception VI) | Nothing simpler enforces it; the owner merges on green, as for `checks`. |
| The pons half of the uat test is owner-attested (PR checkbox) | pons's run happens in another repository | Reading pons's run results needs a cross-repo token for a solo owner's attestation. |
