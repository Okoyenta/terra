# Implementation Plan: Global Stack — Budget, Domain Adoption and Drift Check

**Branch**: `002-global-budget-domains` | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/002-global-budget-domains/spec.md`

## Summary

Create the `global` stack and deliver it in four small PRs, each applied before the next:

1. a bootstrap credential change: a read-only `global-plan` Cloudflare token and all zones on the
   everyday token;
2. the tenancy budget (20 USD; alerts at 1 USD, 50 %, 100 % and 100 % forecast);
3. a zero-change adoption of every Cloudflare zone, DNS record and two zone settings through
   `import` blocks, with registration settings verified in every plan;
4. a two-settings-per-zone change switching on always-HTTPS and minimum TLS 1.2.

A weekly `drift.yml` plans `global` with read-only credentials. Its plan fails on any change, or
on any zone or record that exists in Cloudflare but not in code, and it then comments on the single
`drift` issue and fails. Cloudflare provider v5 has no registrar resource, so registration settings
are **verified**, not written (spec delta D1, approved). Monthly cost: 0 USD. Details
are in [research.md](./research.md).

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (pinned `.terraform-version` 1.15.5); HCL; Bash for
the inventory and drift scripts

**Primary Dependencies**: providers `oracle/oci ~> 9.15`, `cloudflare/cloudflare ~> 5.30`, and new
`hashicorp/http ~> 3.5` (registrar read, R1); tools as spec 001 plus `jq` and `gh` in CI

**Storage**: `oci` backend, bucket `terraform-state`, key `stacks/global/terraform.tfstate`

**Testing**: `terraform test` with mock providers and `command = plan` for `modules/budget`,
`modules/dns`, `modules/domains` and `stacks/global/tests` (R10). Real proofs are in
`docs/proofs/0002-global-adoption/` (quickstart)

**Target Platform**: OCI tenancy (home region), Cloudflare account, GitHub-hosted runners

**Project Type**: Infrastructure-as-code repository (new root `stacks/global` + 3 modules + CI)

**Performance Goals**: a global plan in under 5 minutes; drift is detected within 7 days, or
immediately when run by hand (SC-006)

**Constraints**: zero changes to live DNS during adoption; 0 USD; no `terraform state`,
`-lock=false` or `-target`; no write credential in plan or drift jobs; constitution I–XI

**Scale/Scope**: 1 budget, 4 alert rules; every zone in the account (count from the inventory,
expected a handful) with all its records; 2 settings per zone; 3 modules; 1 new workflow; 2 changed
workflows; 1 changed script; 1 new Cloudflare token

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Defined only in code; no manual steps left behind (I) | PASS with recorded exception | Zones, records, settings and the budget are imported or created by code. Registration settings are declared in code and verified every plan, but a *change* to them is a deliberate dashboard step (D1, exception E1). Weekly drift check on `global` added; `prod` is added when it exists. No `terraform state` use. |
| 2 | A1; free limits; cost stated (II) | PASS | No compute. 0 USD (budgets, Cloudflare free plan, existing domain renewals unchanged). This feature creates the budget the constitution requires before any server. |
| 3 | No public IP or inbound internet rule (III) | PASS | No network resources. Always-HTTPS / TLS 1.2 tighten existing public sites. |
| 4 | Environments isolated (IV) | PASS | `global` only exposes outputs (zone ids, domain names) read one way; it reads no other stack. |
| 5 | Resources in modules; typed, validated variables; README (V) | PASS | `stacks/global` calls `budget`, `dns`, `domains` only; inputs typed and validated (contracts/modules.md); terraform-docs READMEs. Import blocks live in the stack (they are addresses, not resources). |
| 6 | Destroy/replace justified; rollback; uat test (VI) | PASS | Adoption: 0 add/change/destroy, enforced by the counts check, now including imports (D4). Zones `prevent_destroy`. Secure-transport PR's rollback is a revert. Not server-level: no uat run. Applies only via `apply.yml` on `main`. |
| 7 | No secrets in code; least privilege (VII) | PASS | Alert address and tokens arrive as secrets. Plan and drift jobs hold only read-only tokens. The write token gains zones but no Registrar rights. The read-only token is broad (all zones, read) by necessity (D2). |
| 8 | Nothing that belongs to pons or fabrica (VIII) | PASS | Account-level resources only. |
| 9 | No new vendor lock-in (IX) | PASS | `hashicorp/http` is generic. DNS records are portable data. |
| 10 | Tags, alarms, runbook (X) | PASS with recorded exception | Budget tagged; each alert and the drift check carry a severity and runbook entry. Cloudflare objects cannot carry terra tags without changing live records (E2). Adopted hostnames are existing, not new; their Better Stack monitors come with the brief that takes over their service. |
| 11 | Smallest solution; problem named (XI) | PASS | Each piece maps to an FR. Registrar writes deliberately not built (R1). |

**Post-design re-check (after Phase 1)**: unchanged. Gates 1 and 10 pass only with exceptions E1
and E2. D1–D5 approved by the owner on 2026-12-07; spec amended (Clarifications).

### Spec deltas found during design (approved by the owner 2026-12-07; spec amended)

| ID | Delta | Why |
|---|---|---|
| D1 | FR-007 becomes "registration settings are declared in code and **verified** in every plan; changing them is a deliberate dashboard step followed by a code update" | Cloudflare provider v5 has no registrar resource (R1); the alternatives add a third-party write provider or unreviewed API writes |
| D2 | FR-020's read-only token reads **all** zones in the account (not just the adopted ones) plus Registrar | Required to see a newly added zone (FR-010); read-only, so no extra power |
| D3 | The adoption PR also imports `always_use_https` and `min_tls_version` at their current values | So the secure-transport PR shows real before → after changes (FR-013) instead of opaque "add"s; no live change (FR-011 holds) |
| D4 | Plan counts and the apply count check include `N to import`; `apply.yml` gains `global` | Otherwise an adoption's import count is neither shown nor checked |
| D5 | An unmanaged zone or record fails every read-only global plan (pull request, drift check), not only the drift check; applies see unmanaged records only, because the write token cannot see zones outside its list | A failing precondition is the only way to fail a plan; a `check` only warns. It blocks global applies until the item is adopted or excepted, the intended incident behaviour |

## Project Structure

### Documentation (this feature)

```text
specs/002-global-budget-domains/
├── plan.md              # This file
├── research.md          # Phase 0
├── data-model.md        # Phase 1
├── quickstart.md        # Phase 1
├── contracts/
│   ├── modules.md       # budget, dns, domains interfaces
│   ├── global-outputs.md
│   └── ci-workflows.md  # drift.yml, counts, apply root, credentials
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks (not created here)
```

### Source Code (repository root)

```text
stacks/global/
├── backend.tf           # oci backend, key stacks/global/terraform.tfstate (partial config)
├── providers.tf         # oci (profile), cloudflare (env token), http
├── versions.tf
├── variables.tf         # tenancy_ocid, region, oci_profile, cloudflare_account_id, alert_email, cloudflare_read_token
├── budget.tf            # module "budget"
├── domains.tf           # merges per-domain locals; module "dns" (for_each); module "domains"
├── domain_<name>.tf     # one locals file per domain: zone, settings, registration, records (PR 3)
├── imports.tf           # import blocks for zones, records, settings (PR 3)
├── outputs.tf           # zone_ids, domain_names, budget_id
├── README.md
└── tests/global.tftest.hcl

modules/budget/          # main.tf variables.tf outputs.tf versions.tf README.md tests/
modules/dns/             # zone, records, 2 settings, unmanaged-record guard
modules/domains/         # unmanaged-zone guard, registrar verification (read-only)

bootstrap/cloudflare.tf  # + "global-plan" token; key_consumers in outputs.tf
.github/workflows/drift.yml       # new
.github/workflows/apply.yml       # root choice + 4-number counts + read token
.github/workflows/plan.yml        # read token variable
scripts/plan-comment.sh           # 4-number counts
scripts/run-tests.sh              # discover stacks/*/tests
scripts/cloudflare-inventory.sh   # new, read-only
docs/runbook.md                   # budget-any-spend, budget-half, budget-exceeded, budget-forecast, drift, registrar-change
docs/github-settings.md           # new secrets, drift label
docs/proofs/0002-global-adoption/ # inventory.json, README.md, drift.md
docs/proofs/0002-global-secure-transport.md
```

**Structure Decision**: one new root `stacks/global` that only calls modules, plus three
single-job modules. Delivery is four PRs in order: (1) bootstrap credentials + counts/apply/run-tests
changes; (2) budget + drift workflow; (3) adoption; (4) secure transport. Each PR is applied and
verified before the next opens, so any breakage points to one change.

## Complexity Tracking

| Exception | Rule | Reason | Ends when |
|---|---|---|---|
| E1: registration settings are verified, not written; changing one is a dashboard step | I (nothing changed by hand) | Cloudflare provider v5 has no registrar resource (R1) | Cloudflare v5 ships a registrar resource: then import the settings and drop the `http` check |
| E3: `appliedintelligent.com`'s registration settings are not verified (`registration_exceptions`) | I, FR-007 | The domain is registered at Spaceship (T015, 2026-12-07). Cloudflare's Registrar API cannot see it: the registrations list is empty and the single-domain read returns 404. Spaceship has no provider terra uses. The owner keeps auto-renew, transfer lock and privacy on at Spaceship by hand, and checks them in the monthly cost review | The domain is transferred to Cloudflare Registrar: then remove the exception, declare its `registration`, and the plan verifies it |
| E2: Cloudflare zones and records carry no terra tags | X (every resource tagged) | Adding tags or comments would change live records, which breaks the zero-change adoption; ownership is shown by global state and the unmanaged guard | A later PR may add record tags deliberately, one zone at a time |
