# Implementation Plan: Alert Mail

**Branch**: `012-alert-mail` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/012-alert-mail/spec.md`

## Summary

Production monitoring gets one address to send from, `monitoring@alerts.appliedintelligent.com`, through
Oracle's Email Delivery.

- **global**: the sending subdomain, its signing key, the sender and three new records. Nothing existing
  changes (R2, R3).
- **prod**: six alarms, for volume and for mail that does not arrive, through `prod-alerts` (R7).
- **bootstrap**: an identity that can only send from that address, its credential, and the vault secret
  `pons-alert-mail-smtp` (R4, R9).
- **Rotation**: a GitHub variable lists one or two credentials, so old and new overlap with no code change
  (R8).
- **Log filter**: Oracle's provider does not hide this password when a credential is removed, so the two
  workflows redact their plan logs first, with a filter that is itself corrected (R6).

Four pull requests change live resources (R10); a fifth records the proofs. **Expected monthly cost**: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash; Python 3 standard
library on the server, for the proof only

**Primary Dependencies**: `oracle/oci`, `cloudflare/cloudflare` v5; no new provider

**Storage**: one secret in `prod-vault`; the password is also in bootstrap's private state

**Testing**: `terraform test` with mocks (modules, `bootstrap`, `global`, `prod`);
`scripts/tests/alert-mail.test.sh`; real checks in quickstart.md

**Target Platform**: OCI `eu-frankfurt-1`, compartment `ai/prod`; Cloudflare zone `appliedintelligent.com`

**Project Type**: Infrastructure-as-code repository

**Performance Goals**: an alert arrives within 5 minutes

**Constraints**: no existing record changes; no password in code, plans, logs or outputs; no
`-target` or `-lock=false`; alarms exist before anything can send

**Scale/Scope**: 2 new modules, 1 extended; 19 resources added, 5 changed in place, 0 destroyed; 5 PRs

No open NEEDS CLARIFICATION. Seven items are confirmed on the first real run, each with a fallback
(research.md, V1–V7).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with one exception recorded in Complexity Tracking.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | All resources in code. The rotation variable is an input holding labels, like the existing GitHub variables. Lifting a block on the owner's address is an incident step, not configuration. |
| 2 | A1, free limits, cost (II) | PASS | No compute. 0 USD within 3,000 emails a month; warning at 80 a day, and the budget behind it (R1). |
| 3 | Zero public exposure (III) | PASS | Outbound only, over the existing path. |
| 4 | Isolation (IV) | PASS | Nothing reads prod: alarms query metrics by compartment, and `global` writes into `ai/prod` as it does into `ai/uat`. `pons-uat-dev` is refused. |
| 5 | Modular (V) | PASS | `modules/alert-mail` and `modules/mail-alarms`; `ci-identity` extended. Typed and validated inputs; READMEs generated. |
| 6 | Change safety (VI) | PASS | Nothing destroyed. Rollback in R10. Not server-level, so no uat run. |
| 7 | Secrets, least privilege (VII) | PASS | One right, one credential type, one reader. Plan logs redacted (R6). Rotation without a code change (R8). |
| 8 | Boundaries (VIII) | PASS | Alertmanager, its rules and recipients are pons's. Handover by vault secret. |
| 9 | Portability (IX) | PASS | Standard SMTP; no ADR needed. |
| 10 | Observable (X) | PASS with recorded exception | Six alarms with severity and runbook entries, in the next pull request after the sender and before first use. Tags on every resource that supports them. |
| 11 | Simplicity (XI) | PASS | No return path, DMARC reports or extra domain records. Problem named: alerts nobody sees. |

## Project Structure

### Documentation (this feature)

```text
specs/012-alert-mail/
├── plan.md
├── research.md                    # R1–R11, V1–V7
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── alert-mail-secret.md       # what pons gets and must do
│   └── rotation.md                # routine and after a leak
├── checklists/requirements.md
└── tasks.md                       # /speckit-tasks
```

### Source Code (repository root)

```text
# PR 1: rights and log filter
bootstrap/identities.tf  bootstrap/tests/invariants.tftest.hcl
.github/workflows/{plan,apply}.yml           # redact the raw plan log
scripts/plan-comment.sh                      # filter handles escaped quotes and changed values
scripts/tests/alert-mail.test.sh             # filter present and complete; grows in PR 4

# PR 2: sender
modules/alert-mail/                          # domain, DKIM key, sender; output dns_records
stacks/global/alert-mail.tf                  # finds ai/prod by name, calls the module
stacks/global/domains.tf                     # merges the three records
stacks/global/tests/global.tftest.hcl

# PR 3: alarms
modules/mail-alarms/
stacks/prod/alert-mail.tf  stacks/prod/tests/
docs/runbook.md                              # alert-mail-volume, alert-mail-undelivered

# PR 4: credential
modules/ci-identity/                         # smtp_credentials, smtp_secret
bootstrap/{identities,variables,outputs}.tf  bootstrap/tests/invariants.tftest.hcl
.github/workflows/{plan,apply}.yml           # ALERT_MAIL_CREDENTIALS
scripts/alert-mail-proof.sh  scripts/scope-proof.sh  scripts/tests/alert-mail.test.sh
docs/runbook.md                              # alert-mail-rotate, alert-mail-missing
docs/pons/alert-mail.md  docs/github-settings.md  docs/proofs/0012-alert-mail.md
specs/001-*/{contracts/vault-secrets.md,data-model.md}   # new secret; SMTP rule relaxed for one identity
README.md  CLAUDE.md  terra Infrastructure Repository Build Guide.md
```

**Structure Decision**: two small modules, because the sender and its alarms are in different stacks (R2).
Both bootstrap changes cannot be one pull request: the pipeline must hold its new rights before it can use
them (R5).

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because | Ends when |
|-----------|------------|-------------------------------------|-----------|
| The sender (PR 2, `global`) and its alarms (PR 3, `prod`) are not in the same change (X) | They are in different stacks, and each pull request covers one stack | One pull request for both stacks would still need two applies. Nothing can send before PR 4, so the sender is never in use without alarms | PR 3 is applied |
