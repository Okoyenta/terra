# Implementation Plan: Bootstrap and the Change Pipeline

**Branch**: `001-bootstrap-change-pipeline` | **Date**: 2026-12-06 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-bootstrap-change-pipeline/spec.md`

## Summary

Lay the foundation every later brief builds on: repository checks and plan-and-mock tests on
every commit; a `bootstrap` root, run once from the owner's laptop and thereafter only through
CI with approval, that creates the `ai` compartment tree, one vault per environment, three
private versioned state stores in a separate `terraform` compartment, and every OCI identity,
policy and key plus the Cloudflare tokens issued by a bootstrap-only token creator; and a GitHub
Actions pipeline that posts plans with read-only credentials and applies only from `main` after
the owner approves, in one GitHub Environment per credential. Done is a recorded lock proof,
store proof and per-credential scope proof. Monthly cost: 0 USD. Technical decisions are in
[research.md](./research.md).

## Technical Context

**Language/Version**: Terraform `~> 1.14` (≥ 1.12 for the native `oci` backend); HCL; Bash for
the proof script

**Primary Dependencies**: providers `oracle/oci ~> 9.15`, `cloudflare/cloudflare ~> 5.30`,
`hashicorp/time ~> 0.14`; tools pre-commit (`pre-commit-terraform` hooks), tflint, trivy,
terraform-docs, OCI CLI (proofs only); GitHub Actions

**Storage**: OCI Object Storage via the `oci` backend: buckets `terraform-state`,
`terraform-state-bootstrap`, `terraform-state-uat` in compartment `terraform`

**Testing**: `terraform test` with `mock_provider` and `command = plan` only; no credentials in
the test job (R3). Real-resource proofs are a recorded manual procedure (R12)

**Target Platform**: OCI home region (owner's choice, prerequisite), Cloudflare account,
GitHub-hosted Linux runners (amd64) and the owner's laptop (Windows, Git Bash)

**Project Type**: Infrastructure-as-code repository (one Terraform root plus modules and CI)

**Performance Goals**: checks and tests complete on a pull request in under 5 minutes; a key
rotation end to end in under 30 minutes (SC-007)

**Constraints**: 0 USD/month; no private key or plan secret in logs or state where avoidable;
no `terraform state` subcommands, `-lock=false` or `-target`; constitution I–XI

**Scale/Scope**: 1 root (`bootstrap`), 7 new modules, 5 compartments, 3 vaults, 3 state buckets,
9 users, 9 groups, 3 dynamic groups, ~10 policies, 4 Cloudflare tokens, 5 workflows, 6 GitHub
Environments

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Defined only in code; no manual steps left behind (I) | PASS with recorded exceptions | Everything rented is in `bootstrap/`. Unavoidable manual steps (accounts, home region, Cloudflare token-creator, first laptop run, GitHub Environment settings) are a README checklist and listed below in Complexity Tracking. State moves by backend migration, not `terraform state`. |
| 2 | A1; free limits; cost stated (II) | PASS | No compute. Cost 0 USD stated in spec and here (virtual vaults, software keys, ~KB state, alarms and ONS email all Always Free). |
| 3 | No public IP or inbound internet rule (III) | PASS | No network resources. State buckets `NoPublicAccess`, no pre-authenticated requests. |
| 4 | Environments isolated (IV) | PASS | uat credential confined to `ai:uat` + uat store; everyday credential has no rights in `ai:uat`; per-env dynamic groups read only their own vault; uat reads no other stack's state (R13). |
| 5 | Resources in modules; typed, validated variables; README (V) | PASS | `bootstrap/` only calls modules; every variable typed, described, validated where costly (names, bucket names, key paths, emails); terraform-docs READMEs. |
| 6 | Destroy/replace justified; rollback; uat test (VI) | PASS | Greenfield. Compartments `enable_delete = false`, buckets versioned. No server-level change, so no uat run. Applies only from `main` with approval; plan jobs read-only. |
| 7 | No secrets in code; least privilege (VII) | PASS | Private keys generated outside and never in state (R9); issued keys go to vaults or sensitive outputs; one narrow identity per job (R5); state stores reachable only per bucket name. |
| 8 | Nothing that belongs to pons or fabrica (VIII) | PASS | terra issues credentials and grants reads; pons reads secret values with its own identity. |
| 9 | No new vendor lock-in (IX) | PASS | Only OCI/Cloudflare identity and the S3-compatible key model. |
| 10 | Tags, alarms, runbook (X) | PASS | `env = "shared"`, `stack = "bootstrap"`, `managed_by = "terra"` (role where applicable); storage alarm per state bucket with severity and runbook entry; ONS topic to owner. |
| 11 | Smallest solution; problem named (XI) | PASS | Each identity and module maps to one FR; OIDC federation and policy-as-code deferred. |

**Post-design re-check (after Phase 1)**: unchanged, all PASS. Three spec deltas need the
owner's confirmation (given 2026-12-06, see below); none breaks a gate.

### Spec deltas found during design (approved by the owner 2026-12-06; spec amended)

| ID | Delta | Why |
|---|---|---|
| D1 | Add two read-only plan identities (`terraform-ci-plan`, `terraform-identity-plan`) and `*-plan` environments | A pull request must post a plan (FR-023) but must never hold a write credential (FR-026). |
| D2 | pons also gets read access to instances and VNICs in `ai:prod`, `ai:uat`, `ai:dev` (amend FR-017) | The tag-based dynamic inventory pons uses (constitution VIII) cannot work with secret access alone. |
| D3 | Bucket-to-bucket denial for media-storage and R2 keys (US4 scenario 5) is proven in briefs 7 and 8, when the buckets exist | The buckets do not exist yet; this feature proves those keys reach no state store or other compartment. |

## Project Structure

### Documentation (this feature)

```text
specs/001-bootstrap-change-pipeline/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R1–R13
├── data-model.md        # Phase 1: compartments, stores, identities, policies, keys, environments
├── quickstart.md        # Phase 1: first run, state move and the proofs
├── contracts/
│   ├── bootstrap-outputs.md     # what other stacks, pons and fabrica may rely on
│   ├── ci-workflows.md          # workflow triggers, environments, inputs, plan comment format
│   └── vault-secrets.md         # secret names, contents and readers
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
bootstrap/
├── versions.tf             # required_version, providers, no backend on first run
├── backend.tf              # added after the first run (oci backend, partial config)
├── providers.tf            # oci (owner profile or CI env), cloudflare (token-creator)
├── main.tf                 # module calls only
├── variables.tf            # typed, described, validated
├── outputs.tf              # see contracts/bootstrap-outputs.md
├── terraform.tfvars.example
├── keys/                   # committed public keys only: <identity>-<yyyymm>.pub.pem
├── tests/
│   └── invariants.tftest.hcl   # mock providers; policy, bucket and tag assertions
└── README.md               # prerequisites, first run, state move, rotation, recovery
modules/
├── compartment/            # one compartment, delete-protected
├── state-store/            # private versioned bucket + storage alarm
├── vault/                  # virtual vault + software master key
├── ci-identity/            # user + group + capabilities + API keys / customer secret keys + policy
├── server-identity/        # per-env dynamic group + own-vault read policy
└── cloudflare-token/       # account token + yearly rotation; optional vault secret write
├── alert-topic/            # ONS topic + owner email subscription (destination for bootstrap alarms)
    (each: main.tf, variables.tf, outputs.tf, versions.tf, tests/, README.md)
.github/workflows/
├── checks.yml              # pre-commit + terraform test on every push/PR, no credentials
├── plan.yml                # PR: changed roots → plan → PR comment (*-plan envs)
├── apply.yml               # push to main: plan → approval → apply (*-apply envs); replace input
├── scope-proof.yml         # workflow_dispatch: per-environment scope cases
└── (uat.yml, uat-reaper.yml, drift.yml, dev start/stop arrive in later briefs)
scripts/
└── scope-proof.sh          # OCI CLI denied/allowed cases per identity
docs/
├── runbook.md              # state-store growth, lock stuck, state restore, vault deletion, key exposure
├── proofs/0001-bootstrap-scope.md
└── adr/                    # (none required by this feature)
.terraform-version  .tflint.hcl  .pre-commit-config.yaml  .trivyignore.yaml  .gitignore
README.md                   # repo overview, manual prerequisites checklist, rotation table
```

**Structure Decision**: one Terraform root, `bootstrap/`, wiring seven single-purpose modules, per
constitution V; `stacks/` is not created here. Modules that later stacks reuse (`state-store`,
`vault`) are environment-agnostic.

## Complexity Tracking

| Exception | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Manual steps: accounts, home region, Cloudflare token-creator, owner's own access, first laptop run, GitHub Environments and branch protection (I) | Nothing can create the first credential that creates the others; GitHub settings are outside OCI/Cloudflare | Managing GitHub as code adds another powerful credential for a one-time setup |
| `terraform-identity` can manage policies in tenancy, i.e. it is admin-equivalent (VII) | Bootstrap must create identities and policies | No narrower OCI right can create policies; it is held only in `identity-apply`, used only from `main` after approval, with guards on the admin group and admin policy (R5, V2) |
| Pages deploy token covers all Pages projects (VII) | Cloudflare cannot scope Pages edit to a project | Brief 8 evaluates Pages' Git integration, which needs no token |
