# Implementation Plan: Login Addresses — the public sign-in address and the owner-only administration address

**Branch**: `014-auth-addresses` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/014-auth-addresses/spec.md`

## Summary

Two routes on the `app` server's existing tunnel and a sign-in monitor:

- **`auth`** (public) and **`auth-admin`** (Access, owner only) are added to `servers.app.routes`.
  - Both go to Caddy on `localhost:80`.
  - `modules/tunnel` derives the DNS names, the ingress rules and the `prod-app-auth-admin` Access
    application, unchanged (R1).
  - Global accepts both names as prod's (R2).
- **Sign-in monitor**: `auth` gets a Better Stack keyword monitor on `/health/ready` that expects
  `"UP"`, Keycloak's readiness page, which checks its database (R3).
  - `modules/uptime-monitor` takes per-address settings (R4).
  - Its single switch becomes `site_monitors_enabled`, a `map(bool)` validated against the monitored
    addresses (R5).
  - The apex and staging monitors plan with no change (R6).
- **Docs**: runbook entry `sign-in-down`; pons contract `docs/pons/auth-addresses.md` for pons
  brief 6 (Keycloak).

PRs: 1 global (accept names, no live change), 2 prod (addresses + paused monitor), later 3 prod
(switch-on). Cost: 0 USD; 3 of 10 free monitors.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL. Cross-variable
validation needs ≥ 1.9; the repo requires ≥ 1.12.

**Primary Dependencies**: `cloudflare/cloudflare` v5 and `BetterStackHQ/better-uptime ~> 0.22`
(0.22.5 locked), already pinned in prod. No lock file change.

**Storage**: `oci` backend, keys `stacks/global/terraform.tfstate` and `stacks/prod/terraform.tfstate`.

**Testing**:
- `terraform test`, plan only, with mocks:
  - `modules/uptime-monitor/tests/uptime_monitor.tftest.hcl`: keyword monitor, per-address switch, an
    unknown key fails, a default site is unchanged.
  - `stacks/prod/tests/prod.tftest.hcl`: `auth` public with no Access application; `auth-admin` with
    the people policy only; the auth monitor's URL, keyword and name; the switches; seven owned
    hostnames; `monitor` refused on a non-public route.
  - `stacks/global/tests/global.tftest.hcl`: the two names.
- Real proofs in `docs/proofs/0014-auth-addresses.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: Cloudflare (zone appliedintelligent.com, the `prod-app` tunnel, Zero Trust
Access) and Better Stack (the same team as specs 004, 009 and 013).

**Project Type**: Infrastructure-as-code. One module changes its interface (uptime-monitor), two roots
change (global, prod), and the tunnel module is reused unchanged.

**Performance Goals**: The monitor checks every 3 minutes, and an email arrives within 10 minutes of
a sign-in failure (SC-005).

**Constraints**:
- 0 USD.
- No change to existing monitors or records (FR-009, SC-003).
- No destroy or replace in prod.
- No server-level change, so no uat run.
- No `-target` and no `terraform state` subcommands.

**Scale/Scope**:
- prod: +2 routes (+2 DNS records, +1 Access application, 1 tunnel configuration in place), +1
  monitor, 1 variable replaced.
- global: +2 accepted names.
- docs: 1 runbook entry, 1 pons contract.

No open NEEDS CLARIFICATION. Two items are verified at the apply, each with a fallback: V1 (does a
keyword monitor also fail on a 503?) and V2 (are keyword monitors free?). Both fall back to
`expected_status_code` [200].

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Routes, records, the Access application, the monitor and its switch are all in code. Global's guard plus the weekly drift check catch hand edits at the new names, and a hand pause shows in the plan. |
| 2 | Free, cost stated (II) | PASS | Cloudflare free plans; 3 of 10 free Better Stack monitors. **0 USD**. No compute change. |
| 3 | Zero public exposure (III) | PASS | Only the tunnel; no IP, NSG or security list change. `auth` is public by design (it is the sign-in page; FR-001). `auth-admin`, a non-public hostname, is behind Access. Only the readiness path of the management port is published (contract C3). |
| 4 | Isolation (IV) | PASS | prod only; global gains no read of prod. uat and dev are untouched. |
| 5 | Modular (V) | PASS | Monitor logic stays in `modules/uptime-monitor`. New inputs are typed, described and validated (switch keys, `monitor` only on public routes, path starting with `/`). README regenerated. Routes stay in the servers list. |
| 6 | Change safety (VI) | PASS | Additions plus one tunnel configuration in place; nothing destroyed or replaced. Rollback is a revert of PR 2 (removes the two records, the application and the monitor), then PR 1. Not server-level, so no uat run. |
| 7 | Secrets, least privilege (VII) | PASS | No new secret. `auth-admin` admits only the owner's email, not the CI token. |
| 8 | Boundaries (VIII) | PASS | terra rents names, the route, Access and the monitor. Keycloak, Caddy rules, the admin-path refusal and the health exposure are pons (contract). |
| 9 | Portability (IX) | PASS | A plain HTTPS health URL with a keyword; any monitor or login service can take it. |
| 10 | Observable (X) | PASS | The new public hostname gets its monitor in the same change, named CRITICAL with runbook `sign-in-down` and the tag marker. DNS records carry the marker comment. The tunnel's down-alert already covers `app`. |
| 11 | Simplicity (XI) | PASS | The problem: every product's sign-in depends on one address, and its admin pages control all accounts. Two map entries, one module interface widened, no new module. |

## Project Structure

### Documentation (this feature)

```text
specs/014-auth-addresses/
├── spec.md
├── plan.md                  # this file
├── research.md              # R1–R8, V1–V2
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── global-and-prod.md   # PRs, inputs, expected plan, runbook entries
│   └── pons-handover.md     # C1–C8, published as docs/pons/auth-addresses.md
├── checklists/requirements.md
└── tasks.md                 # /speckit-tasks
```

### Source Code (repository root)

```text
stacks/global/                               # PR 1
├── domain_appliedintelligent_com.tf         # records_owned_elsewhere += auth, auth-admin
└── tests/global.tftest.hcl

modules/uptime-monitor/                      # PR 2
├── main.tf                                  # per-host url/type/keyword/runbook; paused from map
├── variables.tf                             # hostnames object map, enabled map(bool) + key validation
├── README.md
└── tests/uptime_monitor.tftest.hcl
stacks/prod/                                 # PR 2
├── servers.tf                               # route.monitor (validated); app += auth, auth-admin
├── main.tf                                  # site_monitors from public routes + monitor settings
├── variables.tf                             # sites_monitored → site_monitors_enabled
├── README.md
└── tests/prod.tftest.hcl
docs/runbook.md                              # PR 2: sign-in-down; site-down updated
docs/pons/auth-addresses.md                  # PR 2, new (contracts/pons-handover.md)
docs/proofs/0014-auth-addresses.md           # PR 2 template; owner fills in after the applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md   # PR 2: switch name, new names

stacks/prod/variables.tf                     # PR 3, later: site_monitors_enabled default gains auth = true
```

**Structure Decision**: global first, because its guard must accept the names before prod creates
them. The module change ships with prod, its only user.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| `auth` is a public hostname | Every product's users sign in there. Constitution III requires Access only on non-public names. | Access on `auth` would block sign-in; the admin pages get their own name instead. |
| The monitor relies on a Caddy route that pons builds | Keycloak serves readiness on a management port that is not public | Routing the tunnel to port 9000 directly would put software knowledge in terra and need a path rule. |
