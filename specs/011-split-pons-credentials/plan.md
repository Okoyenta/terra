# Implementation Plan: Separate pons credentials for production and for test and development

**Branch**: `011-split-pons-credentials` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/011-split-pons-credentials/spec.md`

## Summary

pons gets a second cloud identity, `pons-uat-dev`, and a second login key, `pons-ci-uat-dev`, for uat
and dev. The existing `pons` identity and `pons-ci` key are left with production only.

- **Identities**: one more entry in bootstrap's identity map, using the existing module. `pons` loses
  its six uat and dev statements (R2). One apply: 6 added, 3 changed, 0 destroyed (R3).
- **Login keys**: a file swap in `stacks/uat/keys` and `stacks/dev/keys`. Servers ignore key changes
  after creation, so dev's plan is empty and no server is touched (R4).
- **Tests**: exact rights for each identity, and a script that compares the real key files (R5).
- **Proof**: `scope-proof.sh` covers both identities. A refusal counts only if the owner can run the
  same command (R6).
- **Documents**: rotation for all four keys, and a credentials contract for pons (R8).

Two pull requests (R9): bootstrap, then the keys with a uat run.

**Expected monthly cost**: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash

**Primary Dependencies**: `oracle/oci ~> 9.15`; OCI CLI, `cloudflared` and OpenSSH on the owner's laptop
for the proofs

**Storage**: bootstrap's state only; no new secret in any vault

**Testing**: `terraform test` with mocks (`bootstrap`); `scripts/tests/login-keys.test.sh` and
`scripts/tests/scope-proof-pons.test.sh`, both through `scripts/run-tests.sh`; real checks per
quickstart.md into `docs/proofs/0011-split-pons-credentials.md`

**Target Platform**: OCI eu-frankfurt-1, tenancy identity; compartments `ai/prod`, `ai/uat`, `ai/dev`

**Project Type**: Infrastructure-as-code repository (no new stack, module or workflow)

**Performance Goals**: none

**Constraints**: nothing production is built from changes, and its drift check stays clean; no server replaced, restarted or changed; no private key in
the repository, state or logs; no `-target`, `-lock=false` or `terraform state`

**Scale/Scope**: 6 resources added, 3 changed; 3 public key files added and 2 removed; 1 script
extended; 2 script tests; 2 PRs

No open NEEDS CLARIFICATION. Three items are confirmed on the first real run (research.md, verify list).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with one exception recorded in Complexity Tracking.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Identity, rules and public keys are in code. Key pairs are made by hand outside it, as spec 001 FR-021 requires. |
| 2 | A1, free limits, cost (II) | PASS | No compute added; 0 USD. The uat run fits the allowance. |
| 3 | Zero public exposure (III) | PASS | No network, tunnel or Access change. |
| 4 | Isolation (IV) | PASS | Strengthens it: no pons credential spans prod and another environment. uat and dev share one set; the owner accepted that risk, and no push-capable git credential may be on dev (FR-015). |
| 5 | Modular (V) | PASS | `modules/ci-identity` unchanged; no new variable. Bootstrap README regenerated. |
| 6 | Change safety (VI) | PASS with recorded exception | Nothing destroyed; rollback is a revert and apply (R3). PR 2 is server-level and gets a uat run. Exception: that run has no pons playbook. |
| 7 | Secrets, least privilege (VII) | PASS | The purpose of the change. Only public halves are committed. Rotation documented for all four keys. |
| 8 | Boundaries (VIII) | PASS | terra sets keys at first start only; the swap on the running dev server is pons's. Handover through the contract and vault secrets. |
| 9 | Portability (IX) | PASS | Nothing new vendor-specific. |
| 10 | Observable (X) | PASS | No server, bucket or hostname added, so no new alarm. Identity resources carry the standard tags. Runbook gains `login-key-rotate`. |
| 11 | Simplicity (XI) | PASS | One map entry and a key file swap. Problem named: branch code holding production credentials. |

## Project Structure

### Documentation (this feature)

```text
specs/011-split-pons-credentials/
├── plan.md              # This file
├── research.md          # Phase 0: R1–R10 and the verify list
├── data-model.md        # Phase 1: the two sets, exact rights, keys per server
├── quickstart.md        # Phase 1: offline checks and real proofs
├── contracts/
│   ├── pons-credentials.md   # what pons gets and must do
│   └── scope-proof.md        # cases and rules of the identity proof
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
bootstrap/                                  # PR 1
├── identities.tf                           # pons narrowed; pons-uat-dev added
├── outputs.tf                              # key_consumers
├── keys/pons-uat-dev-<yyyymm>.pub.pem      # from the owner
├── tests/invariants.tftest.hcl
└── README.md
scripts/
├── scope-proof.sh                          # PR 1
└── tests/
    ├── scope-proof-pons.test.sh            # PR 1
    └── login-keys.test.sh                  # PR 2
stacks/uat/keys/  stacks/dev/keys/          # PR 2: pons-ci.pub out, pons-ci-uat-dev.pub in
docs/
├── pons/credentials.md                     # PR 2
├── pons/dev-role.md                        # PR 2: which identity and key reach dev
├── runbook.md                              # PR 2: login-key-rotate
└── proofs/0011-split-pons-credentials.md
README.md                                   # PR 1 cloud keys; PR 2 login keys
specs/{001,005,010}-*/                      # PR 1: amend the single-identity statements (FR-014)
terra Infrastructure Repository Build Guide.md  CLAUDE.md   # PR 2
```

**Structure Decision**: no new root or module. The build guide already has uncommitted edits by the
owner on 2026-12-14; they go first, in their own pull request when the owner says so, and this
feature's edit ships in PR 2 on top of them.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because | Ends when |
|-----------|------------|-------------------------------------|-----------|
| PR 2's uat run has no pons playbook (definition of done: "uat create, pons playbook and destroy") | pons has no playbooks yet, and its brief 1 waits on this change | Waiting for pons would deadlock the two repositories. Logins with each key, through pons's own identity and access token, test everything this change affects | pons's first uat run, recorded in the proof |
