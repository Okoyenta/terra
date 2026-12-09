# Implementation Plan: Off-cloud Backups and Sites — R2 backup stores and Pages projects

**Branch**: `008-r2-backups-pages` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/008-r2-backups-pages/spec.md`

## Summary

Two new modules, called from the global stack:

- **`modules/r2`** creates, from a `stores` map, private Standard-class R2 buckets. Each gets:
  - an expiry rule and a 7-day unfinished-upload rule;
  - an optional lock;
  - a declared, disabled `r2.dev` URL.
- **`modules/pages`** creates, from a `sites` map, Direct Upload Pages projects (no `source`) with
  their custom domains.

`stacks/global/backups.tf` creates two stores:

- `ai-backups-prod`: expire 30 days, lock 30 days;
- `ai-backups-staging`: expire 7 days, no lock.

`stacks/global/sites.tf` creates `site`, `blog-1` and `blog-2` on `www`, `blog` and the second blog's
label. It also adds their proxied CNAMEs (replacing the adopted `www` A record) and three paused
uptime monitors.

Cloudflare offers no usage alert on the free plan (research R4). The weekly drift run instead
checks total R2 storage against 8 GB and opens an issue.

The backup keys, their vault secrets and the deploy token already exist (spec 001) and are
unchanged. Bootstrap only gives the read-only token R2 and Pages read (R5).

There are two PRs, bootstrap then global. The proofs run from the owner's laptop. Cost: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash for the scripts.

**Primary Dependencies**:
- `cloudflare/cloudflare ~> 5.30` (pinned at 5.30.0). It provides `cloudflare_r2_bucket`,
  `_r2_bucket_lifecycle`, `_r2_bucket_lock`, `_r2_managed_domain`, `cloudflare_pages_project`,
  `cloudflare_pages_domain` and `cloudflare_dns_record` (via `modules/dns`).
- `BetterStackHQ/better-uptime`: new in global, same pin as prod, so the lock file is regenerated.
- The proofs need the `aws` CLI v2, `wrangler`, `jq`, `curl` and the OCI CLI on the owner's laptop.

**Storage**: `oci` backend, key `stacks/global/terraform.tfstate`. The new data stores are the two
R2 buckets.

**Testing**:
- `terraform test`, plan only, with mocks:
  - new `modules/r2/tests/r2.tftest.hcl` and `modules/pages/tests/pages.tftest.hcl`;
  - additions to `stacks/global/tests/` and `bootstrap/tests/invariants.tftest.hcl`.
- Real proofs go in `docs/proofs/0008-r2-backups-pages.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: the Cloudflare account (zone appliedintelligent.com, R2, Pages); Better
Stack; GitHub-hosted runners; the owner's laptop for proofs.

**Project Type**: Infrastructure-as-code repository: two new modules, two roots changed, two
workflows extended, three scripts.

**Performance Goals**:
- Apply in minutes; custom domains active within minutes of the apply.
- A test deploy is live within 5 minutes (SC-006).
- Expired backups are gone within 2 days of their age (SC-004).
- The usage check runs weekly.

**Constraints**:
- 0 USD.
- No public store, no `r2.dev` URL, no Git connection on the Pages projects.
- No key in plans, outputs, logs or on disk.
- No `-target`, no `terraform state`.
- Store names must match bootstrap's tokens and secrets.

**Scale/Scope**:
- global:
  - +2 buckets, +2 lifecycles, +1 lock, +2 managed-domain settings;
  - +3 projects, +3 domains;
  - +3 DNS records, with `a-www` replaced;
  - +3 monitors, +3 variables, +4 outputs.
- bootstrap: 2 permission groups added to the read token.
- `plan.yml` guard extended to global; `drift.yml` gains the usage check.
- 7 runbook entries (6 new or extended for the feature, plus `allow-destroy`); 3 scripts; 2 PRs.

**Owner value still needed before PR 2 is planned**: the second blog's subdomain label (spec
Clarifications, research R7). It is a value, not a design question.

There are no open NEEDS CLARIFICATION items. Provider behaviour to confirm at the first plan or
apply is marked **verify** in research.md (R1, R2, R4, R6, R7), each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Stores, rules, lock, the `r2.dev` setting, projects, domains, records and monitors are all in code. Deploys go through fabrica's CI, never a dashboard connection. A record Cloudflare creates on its own is adopted with `import` (R7). The weekly drift check covers global. |
| 2 | Free, cost stated (II) | PASS | Standard storage, inside 10 GB-month, 1M/10M operations; Pages free; 5 of 10 monitors. **0 USD**. The price above the free tier and its 2027 change are stated (R13). |
| 3 | Zero public exposure (III) | PASS | Stores private, `r2.dev` off and declared, no custom domain on a store. The sites are public by purpose, served by Cloudflare's edge, not by our servers; no server gains an inbound path. |
| 4 | Isolation (IV) | PASS | Separate prod and staging stores. Each key is confined to its bucket by token scope, proved both ways. No cross-stack read is added; nothing reads prod. |
| 5 | Modular (V) | PASS | `modules/r2` and `modules/pages` each do one job and configure no provider. Typed, described, validated inputs (names, days, `lock_days ≤ expire_days`, hostnames). terraform-docs READMEs. `modules/uptime-monitor` and `modules/dns` are reused unchanged. |
| 6 | Change safety (VI) | PASS | The guard in `plan.yml` now covers R2 buckets and Pages projects in global (R10). Prod backups are locked for 30 days. Replacing the adopted `www` A record (an unused address, nothing served) is stated in the PR. Rollback for PR 2: a revert with `allow-destroy` while the stores are empty; once pons writes backups, deleting a store is agreed first. Rollback for PR 1: a revert. No server-level change, so no uat run. |
| 7 | Secrets, least privilege (VII) | PASS | No new credential. Backup keys are bucket-scoped, object-only (R3), and reach pons through the prod vault. The deploy token is Pages-only, with the per-project gap accepted (Q3). The read token gains only two `Read` groups. Proof scripts keep keys in memory only. |
| 8 | Boundaries (VIII) | PASS | terra rents the stores, projects, domains and monitors. Backup jobs, encryption and naming belong to pons; site content and the deploy workflow belong to fabrica. Handover is by outputs and the existing vault secrets. |
| 9 | Portability (IX) | PASS | Backups use the S3 API. Sites are static files deployable anywhere. Locks and lifecycle are store settings, not app code. |
| 10 | Observable (X) | PASS, with exception | Each site hostname gets a Better Stack monitor (paused until first deploy, as in spec 004). The new stores are watched by the weekly R2 usage check instead of a native alarm, because Cloudflare has none on this plan (Complexity Tracking). Severity and runbook entry are named on every monitor and the check. Tags: Cloudflare R2 and Pages have no tags, so the README records the gap and the monitor names carry the tag marker. |
| 11 | Simplicity (XI) | PASS | Two stores, three sites, one check. No Infrequent Access, no CORS, no event notifications, no Pages Functions. The problems solved are off-cloud backups and a public face that does not depend on the servers. |

**Guide deviations, following the spec and constitution**:
- R2 keys are made in code by bootstrap and delivered through the prod vault, not by hand.
- `modules/r2` takes `stores` with expiry and lock days, not just lifecycle days.
- The usage alert is a drift-run check.

The guide is updated in PR 2.

## Project Structure

### Documentation (this feature)

```text
specs/008-r2-backups-pages/
├── spec.md
├── plan.md                         # this file
├── research.md                     # R1–R13
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── r2-and-pages-modules.md     # module inputs, outputs, guarantees
│   └── global-and-bootstrap.md     # PR 1, PR 2, handover, workflows, runbook, scripts
├── checklists/requirements.md
└── tasks.md                        # /speckit-tasks
```

### Source Code (repository root)

```text
bootstrap/                          # PR 1
├── variables.tf                    # global_plan_account_permissions += Workers R2 Storage Read, Pages Read
├── cloudflare.tf                   # comment on pages-deploy: Git integration ruled out (spec 008)
└── tests/invariants.tftest.hcl     # asserts both groups

modules/r2/                         # PR 2, new
├── main.tf                         # bucket, lifecycle, lock, managed domain (disabled)
├── variables.tf  outputs.tf  versions.tf  README.md
└── tests/r2.tftest.hcl
modules/pages/                      # PR 2, new
├── main.tf                         # project (no source), domain
├── variables.tf  outputs.tf  versions.tf  README.md
└── tests/pages.tftest.hcl
stacks/global/                      # PR 2
├── backups.tf (new)                # module "r2"
├── sites.tf (new)                  # module "pages", module "site_monitors", site CNAMEs
├── domains.tf                      # merge site records into module.dns records
├── domain_appliedintelligent_com.tf# a-www removed (replaced by the site record)
├── variables.tf                    # blog_2_label, r2_usage_alert_gb, site_monitors_enabled
├── outputs.tf  versions.tf  providers.tf  .terraform.lock.hcl  README.md
└── tests/                          # backups and sites assertions
.github/workflows/plan.yml          # allow-destroy guard also on global's R2 and Pages resources
.github/workflows/drift.yml         # R2 usage check after the global plan
scripts/r2-usage.sh                 # usage check (R4)
scripts/backup-proof.sh             # owner-run proof (R11)
scripts/pages-proof.sh              # owner-run proof (R11)
docs/runbook.md                     # r2-usage, backup-restore, backup-key-rotate, site-down (extended),
                                    # pages-deploy-rotate, pages-domain-pending
docs/proofs/0008-r2-backups-pages.md# owner, after the applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md
```

**Structure Decision**: two PRs, one root each, in the order bootstrap → global (research R12).

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| R2 storage watched by a weekly drift-run check, not a native alarm (constitution X) | Cloudflare's only usage alert needs a Pro plan and does not list R2 storage (R4) | A Pro plan costs 25 USD a month; leaving the stores unwatched breaks X. |
| The site-deploy token can change or delete any Pages project (accepted, Q3) | Cloudflare has no per-project or deploy-only Pages scope (R8) | A second Cloudflare account just for sites doubles zones and accounts for a solo team. |
| The allow-destroy guard extended to part of global | Constitution VI asks data-bearing deletions to be agreed beforehand; global had no guard | Guarding all of global would block routine record edits; `prevent_destroy` would make even an empty-store revert need a code change first. |
| Possible `ignore_changes` on `build_config` / `deployment_configs` (only if the first re-plan is not empty, R6) | The Pages resource has had drift bugs | Living with a non-empty drift plan turns every weekly run into an incident. `source` stays watched either way. |
| Proofs run from the owner's laptop | No CI identity may read the pons secrets, and the deploy token lives in fabrica's CI | Same reason as spec 007: widening a CI identity for a one-off proof. |
