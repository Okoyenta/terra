# Implementation Plan: Sites on Any Domain — one wildcard route per domain, and a registry repository for site images

**Branch**: `017-sites-any-domain` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/017-sites-any-domain/spec.md`

## Summary

One entry per domain in a shared `stacks/domains.yaml`, checked by a new resource-less
`modules/site-domains` and read by bootstrap, global and prod (R1):

- **Bootstrap**: the everyday Cloudflare token's zones come from the list instead of a hand-kept GitHub
  secret (R2).
- **Global**: adopts each listed zone from its entry (R4). The unmanaged-record guard accepts prod's
  wildcard and apex records (R5). Product names may not start with `site-` (R6).
- **Prod**: `modules/tunnel` gains a `wildcards` input. `app` serves `*.<domain>`, and `<domain>` if asked,
  after every exact name (R7). The registry list gains `sites`, and the clean-up holds it (R8).
- **Docs**: runbook entries, contracts for pons and fabrica.

Static sites on Pages, their DNS and the constitution amendments are a later spec (R3).

PRs: 1 bootstrap, 2 global, 3 prod. Cost 0 USD; no new outside monitor.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0`; HCL; YAML for the list; Bash and jq for scripts.

**Primary Dependencies**: `cloudflare/cloudflare ~> 5.30`, `oracle/oci`. No new provider, no lock change.

**Storage**: the existing `oci` backends.

**Testing**: `terraform test`, plan only, mocked, with fixture lists; Bash tests for `changed-roots.sh`,
`registry-cleanup.sh` and the address baseline script. Real proofs: [quickstart.md](./quickstart.md).

**Target Platform**: Cloudflare (listed zones, the `prod-app` tunnel) and Oracle Container Registry.

**Project Type**: Infrastructure as code: one new pure module, two modules and three roots changed.

**Performance Goals**: none beyond the spec; 10 of 10 random names reach the web proxy (SC-001).

**Constraints**:
- 0 USD. No server, IP, inbound rule, Access application or monitor added.
- No existing record, setting or destination changes (SC-002). No destroy or replace.
- Not server-level (`scripts/server-level-paths.txt`), so no uat run.
- uat, dev and `workers` tunnels plan no change.
- No `-target`, no `terraform state` subcommands.

**Scale/Scope**: +1 record, 1 tunnel configuration in place, +1 repository. Per later domain:
1 zone, 2 settings and any existing records adopted, +1 or +2 records.

No open NEEDS CLARIFICATION. Checked at the plans and applies, each with a fallback: V1–V2 in
[research.md](./research.md).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with one recorded
exception (X).*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Domains, routes and the repository are code. Hand-made records still fail global's guard. Adding a zone by hand and adopting it is principle I's own route. |
| 2 | Free, cost stated (II) | PASS | **0 USD**. Site images share the free 20 GiB; the 16 GiB warning exists. |
| 3 | Zero public exposure (III) | PASS | No IP or inbound rule. Wildcard names are public by the owner's decision and arrive only through the tunnel. Existing Access applications are untouched. |
| 4 | Isolation (IV) | PASS | Roots share a file, not state. uat and dev do not read it. |
| 5 | Modular (V) | PASS | Resources stay in modules; the list is validated in `modules/site-domains`; READMEs regenerated. |
| 6 | Change safety (VI) | PASS | Additions plus one configuration in place. Zones keep `prevent_destroy`. Rollback: revert PR 3 (its record destroy needs `allow-destroy`), then 2, then 1. |
| 7 | Secrets, least privilege (VII) | PASS | No new credential. The everyday token stays limited to listed zones. |
| 8 | Boundaries (VIII) | PASS | Which site answers where stays with pons; building images stays with fabrica. |
| 9 | Portability (IX) | PASS | Plain DNS, HTTP and container images. |
| 10 | Observable (X) | **EXCEPTION** | No outside monitor for hosted sites. Tunnel, server and storage alerts cover the shared parts. |
| 11 | Simplicity (XI) | PASS | Problem: each site needs changes in three repositories. One list, one input, no new service. |

## Project Structure

### Documentation (this feature)

```text
specs/017-sites-any-domain/
├── spec.md
├── plan.md                  # this file
├── research.md              # R1–R10, V1–V2
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── stacks.md            # the list, module interfaces, wiring, expected plans, runbook
│   └── handover.md          # docs/pons/ and docs/fabrica/hosted-sites.md
├── checklists/requirements.md
└── tasks.md                 # /speckit-tasks
```

### Source Code (repository root)

```text
stacks/domains.yaml                          # PR 1, new: appliedintelligent.com
modules/site-domains/                        # PR 1, new: pure; variables, outputs, README, tests
bootstrap/                                   # PR 1
├── cloudflare.tf                            # everyday zones from the list
├── variables.tf, terraform.tfvars.example   # everyday_zone_ids removed; domains_file added
└── tests/invariants.tftest.hcl
.github/workflows/plan.yml, apply.yml        # PR 1: TF_VAR_everyday_zone_ids removed
docs/github-settings.md                      # PR 1
scripts/changed-roots.sh, scripts/tests/changed-roots.test.sh   # PR 1: domains.yaml

modules/products/                            # PR 2: refuse names starting with site-
stacks/global/                               # PR 2
├── domains.tf                               # local.domains from the list plus the domain file
├── domain_appliedintelligent_com.tf         # zone_id from the list; records unchanged
└── tests/

modules/tunnel/                              # PR 3: wildcards input, ordered ingress, records
stacks/prod/                                 # PR 3
├── site-domains.tf                          # new: module.site_domains, apex clash check, output
├── main.tf                                  # tunnel["app"] wildcards
├── registry.tf                              # apps += sites
└── tests/
scripts/registry-cleanup.sh and its test     # PR 3: held repositories
scripts/address-baseline.sh and its test     # PR 3, new
docs/runbook.md                              # PR 3: domain-add, domain-retire
docs/pons/hosted-sites.md, docs/fabrica/hosted-sites.md, docs/pons/image-registry.md   # PR 3
docs/proofs/0017-sites-any-domain.md         # PR 3 template
CLAUDE.md, terra Infrastructure Repository Build Guide.md   # PR 3
```

**Structure Decision**: bootstrap first, so the everyday token already covers a zone when global adopts it.
Global before prod, so the wildcard is accepted before it exists; otherwise the next global plan fails.

## Complexity Tracking

| Violation | Why needed | Simpler alternative rejected because | Ends when |
|---|---|---|---|
| X: no outside monitor for hosted sites | The free plan's 10 monitors are for product APIs (owner, 2026-12-29) | One monitor per domain would only test Caddy, which the apex monitor covers | A paid monitoring plan, or a hosted site becomes business-critical |
