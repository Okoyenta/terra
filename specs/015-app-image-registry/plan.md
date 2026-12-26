# Implementation Plan: App Image Registry

**Branch**: `015-app-image-registry` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/015-app-image-registry/spec.md`

## Summary

Built app images get a private home in Oracle Container Registry, one repository per app under
`fabrica/` in `ai/prod`, starting with `fabrica/pons-test` (R1).

- **bootstrap**: two identities with one auth token each: `registry-publish` (push and move labels, no
  delete; secret `registry-publish`, read by the owner only) and `registry-fetch` (read only; secret
  `pons-registry-fetch`, read by pons). Tokens rotate by labels in repository variables, with overlap (R3,
  R4, R7).
- **prod**: `modules/registry` creates the private repositories from one app list (data-model.md).
- **Clean-up**: Oracle's retention policy is console-only and cannot keep "the newest 5", so a daily
  workflow with a third, delete-only identity applies the rule: keep deploy-labelled versions, the newest
  5, and anything younger than 30 days (R5). **This is the alternative FR-013 asks the owner to approve
  before building.**
- **Warning**: the same daily run warns through `prod-alerts` when registry plus media storage reaches
  16 GiB of the 20 GiB free (R8).

Three pull requests (R10). **Expected monthly cost**: 0 USD (R2; verified V1).

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash for the clean-up and
proof scripts

**Primary Dependencies**: `oracle/oci` (existing pin; `oci_artifacts_container_repository`,
`oci_identity_auth_token`); OCI CLI and `jq` in the workflow; `crane` on the owner's laptop for the
proof only. No new provider.

**Storage**: OCIR repositories in `ai/prod`; two secrets in `prod-vault`; tokens also in bootstrap's
private state

**Testing**: `terraform test` with mocks (`modules/registry`, `modules/ci-identity`, `bootstrap`,
`prod`); `scripts/tests/registry-cleanup.test.sh` (rule on recorded listings);
`scripts/tests/registry.test.sh` (outputs, redaction, credential types); real checks in quickstart.md

**Target Platform**: OCI `eu-frankfurt-1`, compartment `ai/prod`; GitHub Actions for the clean-up

**Project Type**: Infrastructure-as-code repository

**Performance Goals**: a fetch on a production server completes for a version of a few hundred MB; the
clean-up runs daily in under 5 minutes

**Constraints**: no token in code, plans, logs or outputs; no repository created by a push; nothing
deleted that FR-011 keeps; no `-target` or `-lock=false`

**Scale/Scope**: 1 new module (`registry`), 1 extended (`ci-identity`); 1 repository, 3 identities, 2
tokens, 2 secrets, 1 workflow, 2 scripts; 3 PRs

No open NEEDS CLARIFICATION. Eight items are confirmed on the first real run, each with a fallback
(research.md V1–V8). V3 (can the publishing credential be refused deletes) is the one whose fallback
returns to the owner.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with exceptions recorded
in Complexity Tracking.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Repositories, identities, tokens, secrets, the clean-up rule and the warning are code. Oracle's console-only retention policy is deliberately **not** used (R5); its default (keep everything) and the off "create on first push" setting are checked by the proof, not changed. Token labels are repository variables, as in spec 012. |
| 2 | A1, free limits, cost (II) | PASS | No compute. 0 USD expected; worst case about 0.04 USD a month; warning at 16 GiB; budget at 1 USD (R2). |
| 3 | Zero public exposure (III) | PASS | Repositories private, fixed in the module and tested; servers fetch outbound through the service gateway (V8); no inbound rule. |
| 4 | Isolation (IV) | PASS | Registry in `ai/prod`; the fetching token is prod-only; `pons-uat-dev` and uat/dev servers get nothing (FR-018). Nothing reads prod state. |
| 5 | Modular (V) | PASS | `modules/registry` (typed, validated app names); `ci-identity` extended like `smtp_credentials`; READMEs regenerated. |
| 6 | Change safety (VI) | PASS | Nothing destroyed. Removing a repository hits the existing prod `allow-destroy` guard. Not server-level: no uat run. Rollback in R10. |
| 7 | Secrets, least privilege (VII) | PASS with recorded exception | Each identity holds one credential type and the narrowest rights Oracle offers (R4). Auth tokens allowed for two identities only. Exception if V3 fails: see Complexity Tracking. |
| 8 | Boundaries (VIII) | PASS | Building (fabrica), logging in and running (pons) stay out; handover by vault secret, outputs and two contract pages. |
| 9 | Portability (IX) | PASS | Standard OCI distribution protocol; no ADR needed. |
| 10 | Observable (X) | PASS with recorded exception | Storage warning, clean-up failure and runbook entries ship with the repository (PR 2). The warning is a scripted check, not an OCI alarm (no verified metric, V6). Tags on repositories. |
| 11 | Simplicity (XI) | PASS with recorded exception | Problem named: GitHub's free storage is too small, and a deleted in-use image breaks a rebuild. A third identity and a workflow are more than the spec's two credentials (Complexity Tracking). |

## Project Structure

### Documentation (this feature)

```text
specs/015-app-image-registry/
├── plan.md
├── research.md                       # R1–R10, V1–V8
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── pons-registry-fetch.md        # what pons gets and must do
│   ├── fabrica-publishing.md         # what fabrica gets and must do (labels, single-platform)
│   └── rotation.md                   # routine and after a leak
├── checklists/requirements.md
└── tasks.md                          # /speckit-tasks
```

### Source Code (repository root)

```text
# PR 1: bootstrap — identities, tokens, secrets, everyday repo rights
modules/ci-identity/{main,variables,outputs}.tf  modules/ci-identity/tests/   # auth_tokens, auth_token_secret
bootstrap/{identities,variables,outputs}.tf      bootstrap/tests/invariants.tftest.hcl
bootstrap/keys/registry-cleanup-<yyyymm>.pub.pem
.github/workflows/{plan,apply}.yml                # TF_VAR_registry_{publish,fetch}_tokens
scripts/scope-proof.sh                            # pons_prod_secrets += pons-registry-fetch
scripts/tests/registry.test.sh
specs/001-*/contracts/vault-secrets.md            # two new secrets; auth-token rule relaxed for two identities

# PR 2: prod — repositories, clean-up, warning, contracts
modules/registry/                                 # repositories; outputs host, namespace, repositories
stacks/prod/registry.tf  stacks/prod/outputs.tf  stacks/prod/tests/prod.tftest.hcl
.github/workflows/registry-cleanup.yml            # daily 03:30 UTC + manual (dry_run, min_age_days, warn_gib)
scripts/registry-cleanup.sh  scripts/tests/registry-cleanup.test.sh  scripts/tests/fixtures/registry/
scripts/registry-proof.sh
docs/runbook.md                                   # registry-storage, -cleanup-failed, -token-rotate, -image-restore, -unreachable, -app-add
docs/pons/image-registry.md  docs/fabrica/image-registry.md  docs/github-settings.md
README.md  CLAUDE.md  terra Infrastructure Repository Build Guide.md

# PR 3: proofs
docs/proofs/0015-app-image-registry.md
```

**Structure Decision**: one module for repositories, because the app list is the only thing that grows;
the clean-up is a script plus workflow, not a module, because it acts on images, which are not Terraform
resources. PR 1 must be applied before PR 2 is planned: the everyday credentials need `repos` rights first.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because | Ends when |
|-----------|------------|-------------------------------------|-----------|
| A third identity, `registry-cleanup`, and a scheduled workflow (XI; spec FR-013) | Oracle's retention policy is console-only (I) and has no keep-newest-N (FR-011b) | Console policy: hand-made, and a stable app's rollback target could be removed. Clean-up by the publishing credential: it would need delete rights (FR-007). | Oracle offers retention in its API/Terraform with a count rule; then replace the workflow |
| Storage warning is a scripted check publishing to `prod-alerts`, not an OCI alarm (X) | No registry storage metric could be confirmed (V6) | GitHub issue only: not the production alarm route (FR-019) | V6 finds a metric; a real alarm replaces the check |
| **V3 failed (2026-12-26)**: the publishing credential can delete versions, and under `fabrica/*` delete a repository or make it public (VII; spec FR-007) | Oracle gives delete and push the same permission; registry-protocol pushes carry no `request.operation` and are refused under any `request.permission` condition (research V3 results), so the push statement is limited by repository name only | None that still lets fabrica push | Oracle matches registry pushes on permission conditions; the owner's decision is recorded in the proof |
