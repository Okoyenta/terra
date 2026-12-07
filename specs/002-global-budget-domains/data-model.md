# Data Model: Global Stack — Budget, Domain Adoption and Drift Check

Entities come from the spec's Key Entities section. The "Lives in" column names where each one is
declared. All values below are configuration in code; none is a secret except the alert address and
the tokens, which arrive as `TF_VAR_*` / environment secrets.

## Budget

| Field | Type | Rule |
|---|---|---|
| amount_usd | number | `> 0`; 20 in global (FR-001, FR-003) |
| target | tenancy OCID | the whole tenancy; from `var.tenancy_ocid`, never hard-coded |
| reset_period | enum | `MONTHLY` |
| alerts | list(Alert), exactly 4 | validated: 4 entries, unique (type, threshold_type, threshold) |
| tags | map | `env = "shared"`, `stack = "global"`, `managed_by = "terra"` |

**Alert**: `type` ∈ {`ACTUAL`, `FORECAST`}; `threshold_type` ∈ {`ABSOLUTE`, `PERCENTAGE`};
`threshold` > 0; `severity` ∈ {`WARNING`, `CRITICAL`}; `runbook` anchor (non-empty);
`recipients` = alert address (sensitive, email format).

Fixed set in global (FR-002):

| Key | Type | Threshold | Severity | Runbook |
|---|---|---|---|---|
| any-spend | ACTUAL | 1 USD (absolute) | WARNING | `budget-any-spend` |
| half | ACTUAL | 50 % | WARNING | `budget-half` |
| exceeded | ACTUAL | 100 % | CRITICAL | `budget-exceeded` |
| forecast | FORECAST | 100 % | WARNING | `budget-forecast` |

Lives in: `modules/budget`, called once by `stacks/global`.

## Domain (one per Cloudflare zone)

| Field | Type | Rule |
|---|---|---|
| name | string | lower-case FQDN; map key; unique |
| zone_id | string | 32 hex chars; import id only (R2) |
| zone_type | enum | as inventoried (`full` expected) |
| settings.always_use_https | `on`/`off` | current value in adoption PR; `on` after the secure-transport PR |
| settings.min_tls_version | `1.0`/`1.1`/`1.2`/`1.3` | current value in adoption PR; `1.2` after |
| registration | Registration or null | null only for a recorded exception (spec Edge Cases) |
| records | map(Record) | every record in the inventory |
| unmanaged_record_exceptions | list(string) | record keys left outside code by recorded exception; default `[]` |

**Registration**: `auto_renew` bool, `locked` bool, `privacy_mode` (`off` or `redaction`), verified against the Registrar
API in every plan (R1).

**Record** (map key = stable, readable slug, for example `mx-1`, `txt-spf`, `cname-www`):

| Field | Type | Rule |
|---|---|---|
| id | string | 32 hex chars; import id only |
| name | string | FQDN as Cloudflare returns it (Punycode) |
| type | string | one of the types Cloudflare supports |
| content | string | exactly as inventoried (`data` for SRV/CAA-style types) |
| ttl | number | `1` (automatic) or 30–86400 |
| proxied | bool | as inventoried; only for proxiable types |
| priority | number or null | required for MX, SRV, URI |
| comment | string or null | as inventoried; null ≠ "" (R2) |
| tags | set(string) | as inventoried; default empty |

**Unmanaged-item key**: `"<type> <name> <content>"` (R5).

Lives in: one `stacks/global/domain_<name_with_underscores>.tf` locals file per domain, merged in
`stacks/global/domains.tf` and passed to `modules/dns` (per zone, `for_each`) and
`modules/domains` (account-wide).

## Inventory (proof artifact, not Terraform)

JSON written by `scripts/cloudflare-inventory.sh`, committed as
`docs/proofs/0002-global-adoption/inventory.json`:
`{ taken_at, account_id, zones: [ { id, name, type, status, settings: {always_use_https,
min_tls_version}, registration: {auto_renew, locked, privacy_mode, status, expires_at} | null, records: [ {id, name, type,
content, data, ttl, proxied, priority, comment, tags} ] } ], oci_budgets: [ {id, display_name} ] }`.

Derived counts: `zones`, `records`, `settings = 2 × zones`, and `expected_imports = zones +
records + settings (+ budget objects if one already exists)`.

## Drift issue

| Field | Rule |
|---|---|
| label | `drift` (created once by hand or by the first run) |
| title | `Drift detected` |
| state | at most one open at a time; closed by the owner after recording the cause |
| comments | one per failing run: root, run link, counts or error, redacted plan |

State transitions: none → open (first failing run) → open plus comments (each further failing
run) → closed (by the owner). A clean run makes no transition.

## Recorded exception

A row in `specs/002-global-budget-domains/plan.md` Complexity Tracking (and later in the runbook)
with: the item (record key or domain + setting), the reason, and the end trigger. Every record
exception also appears in its domain's `unmanaged_record_exceptions`.
