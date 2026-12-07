# Research: Global Stack — Budget, Domain Adoption and Drift Check

Decisions taken in Phase 0. Provider facts were checked against the `cloudflare/cloudflare`
repository docs on `main` (latest release v5.30.0) on 2026-12-07.

## R1 — Domain registration settings: provider v5 has no registrar resource

- **Finding**: `cloudflare_registrar_domain` existed in provider v4 (the build guide names it). v5
  has no registrar resource or data source (`docs/resources` and `docs/data-sources` on `main` list
  none). The constitution pins Cloudflare to v5, and one root cannot use two major versions of the
  same provider.
- **Decision (approved by the owner 2026-12-07, spec delta D1)**: declare each domain's wanted
  registration settings (`auto_renew`, `locked`, `privacy_mode`) in code and **verify them in every
  plan**. Plans read the Registrar API with the read-only token through the `hashicorp/http` data
  source, and a `precondition` fails the plan on any difference. Pull-request plans, applies and the
  weekly drift check therefore all catch a hand change. Changing a setting at all — including the
  first change, if the inventory differs from the wanted value — is a dashboard step that the owner
  does deliberately and records. The code is updated in the same PR, and the plan proves the
  result. That gap is a recorded exception (plan Complexity Tracking).
- **Rationale**: this is the smallest Terraform-native way to keep the settings in code and under
  drift detection. Registration settings change about once in the life of a domain.
- **Alternatives considered**:
  - *Generic REST provider* (e.g. `Mastercard/restapi`) that `PUT`s the registrar endpoint: it
    writes the settings, but it adds a third-party provider holding the write token, and a
    hand-written resource model that must match the API exactly to give zero-change plans. Rejected
    for supply-chain and maintenance cost on a setting that almost never changes.
  - *Script step in `apply.yml`* that calls the API: it writes outside the plan, so the change is
    never shown for review. That breaks constitution VI's "plan posted for every change".
  - *Pin provider v4*: this breaks the constitution's provider rule and the v5 code every later
    brief needs.
  - *Drop the requirement*: this leaves auto-renew unwatched. An expired domain takes email and
    sites down, so this is the costliest failure in the brief.

- **Endpoint (found in T015, 2026-12-07)**: Cloudflare's old `registrar/domains/{name}` endpoint
  reached end of life on 2026-09-27 and no longer returns the settings. The read is
  `GET /accounts/{account_id}/registrar/registrations/{domain}`. It returns `auto_renew`, `locked`,
  `privacy_mode` (`off` or `redaction`), `status` and `expires_at`, under the permission group
  `Registrar Domains Read`. The new API also lists a `PATCH` on the same path. If its body proves
  to accept these fields, a later change can write them through a reviewed mechanism, which would
  end exception E1 sooner. That is still not a Terraform resource, so E1 stands for now.

## R2 — Adopting zones and records with zero changes

- **Decision**: use `import` blocks in `stacks/global` (Terraform ≥ 1.7 `for_each` imports) for:
  every `cloudflare_zone` (id `<zone_id>`), every `cloudflare_dns_record` (id
  `<zone_id>/<record_id>`), and the two `cloudflare_zone_setting`s per zone (id
  `<zone_id>/always_use_https`, `<zone_id>/min_tls_version`). The record attributes in code are
  written from the inventory (R4). `terraform plan -generate-config-out` is used only on the
  owner's laptop with the read-only token, to draft attributes that are then copied into the module
  input shape. Generated files are never committed.
- **Acceptance**: the plan reads `N to import, 0 to add, 0 to change, 0 to destroy`, and N equals the
  inventory count (zones + records + 2 × zones). Any diff is fixed by editing code, typically
  `ttl = 1` vs explicit, `proxied`, an empty `comment` vs null, `settings`, or `tags`.
- **Import blocks stay** after the apply. Once the address is in state they are no-ops, and they
  document where each object came from.
- **Alternatives**: `terraform import` CLI (not reviewed in a plan, and real-backend imports from a
  laptop are forbidden); `cf-terraforming` (useful only for drafting, and its v5 output still needs
  reshaping).

## R3 — Zone settings in the adoption change

- **Decision (spec delta D3)**: the adoption change imports `always_use_https` and
  `min_tls_version` at their **current** values. The secure-transport PR then shows exactly two
  in-place updates per zone (`off → on`, `1.0 → 1.2`, or whatever the inventory shows), which is
  what FR-013 asks for. No other zone setting is managed (FR-011).
- **Alternative**: create the settings resources only in the second PR. Rejected, because the plan
  would then show them as "to add", which hides the actual before/after value from review.
- **Note**: `tls_1_3` and `0rtt` are coupled in v5. Neither is touched by this feature.

## R4 — Inventory

- **Decision**: `scripts/cloudflare-inventory.sh` (read-only token, `curl` + `jq`) lists, for every
  zone visible in the account: zone id, name, type and status; every DNS record with all
  attributes the provider manages; the two settings' values; and the Registrar settings per domain.
  It writes one JSON document. The owner runs it immediately before opening the adoption PR. The
  output is committed as `docs/proofs/0002-global-adoption/inventory.json`, together with a summary
  of counts. All of it is public DNS data or account metadata, and it holds no credential (the
  script never prints the token). It also confirms whether an OCI budget already exists, in which
  case the budget is imported rather than created.

## R5 — Detecting unmanaged zones and records (FR-010)

- **Finding**: a plan only sees objects in code, so a record or zone created by hand is invisible
  to it.
- **Decision**: read the live list and fail the plan with a `precondition` when something is
  unmanaged:
  - Records: inside the `dns` module, data source `cloudflare_dns_records` (`zone_id`,
    `max_items` above the zone's record count). Compare by the key
    `"<type> <fqdn> <content>"` (record ids of new, not-yet-created records are unknown at plan
    time, so ids cannot be the key). The live keys must be a subset of the configured keys plus the
    module's `unmanaged_record_exceptions`.
  - Zones: inside the `domains` module, data source `cloudflare_zones` filtered by account. Every
    live zone name must be in the configured domains.
- **Why `precondition`, not `check`**: a `check` only warns and leaves the exit code clean
  (CLAUDE.md). A failing precondition makes the PR plan, the apply and the drift check fail
  visibly. The cost is that a hand-made record blocks global applies until it is adopted or
  excepted — the intended incident behaviour.

## R6 — Credentials (spec deltas D2; FR-019, FR-020)

- **Everyday (write) token**, a bootstrap change: add every adopted zone to
  `TF_VAR_EVERYDAY_ZONE_IDS`; the existing zone permissions (`DNS Write`, `Zone Settings Write`,
  `Zone Write`) already cover records, settings and zones. It needs no Registrar write, because
  nothing writes registration (R1).
- **New read-only token `global-plan`**, issued by bootstrap and held in `everyday-plan` as
  `CLOUDFLARE_API_TOKEN`. It gets zone `Zone Read`, `DNS Read` and `Zone Settings Read` on **all
  zones in the account** (`com.cloudflare.api.account.zone.*`), and account Registrar read.
  Reading every zone is what lets the drift check see a newly bought domain (R5). It is read-only,
  so the broader scope opens nothing. Exact permission-group names are resolved by bootstrap's
  existing name lookup, which fails the bootstrap plan loudly if a name is wrong.
- The apply job uses the everyday token for the provider. It still needs Registrar read for the
  `http` data source (R1), so it also gets the read-only token, as a separate secret
  `CLOUDFLARE_READ_TOKEN`. That way the write token never needs Registrar rights.
- **Budget**: the existing `terraform-ci` (manage usage-budgets in tenancy) and `terraform-ci-plan`
  (read usage-budgets) policies already suffice. No OCI identity change.

## R7 — Budget

- **Decision**: `oci_budget_budget` in the tenancy (root compartment), `target_type =
  "COMPARTMENT"`, `targets = [tenancy_ocid]`, `amount = 20`, `reset_period = "MONTHLY"`. Four
  `oci_budget_alert_rule`s: `ACTUAL`/`ABSOLUTE` 1; `ACTUAL`/`PERCENTAGE` 50; `ACTUAL`/`PERCENTAGE`
  100; `FORECAST`/`PERCENTAGE` 100. Each has `recipients = var.alert_email` and a `message` that
  starts with its severity and runbook anchor (budget alerts have no severity field). Budgets and
  alert rules are free.
- **Severities**: 1 USD → WARNING (`budget-any-spend`); 50% → WARNING (`budget-half`); 100% actual
  → CRITICAL (`budget-exceeded`); 100% forecast → WARNING (`budget-forecast`).
- **Tags**: `env = "shared"`, `stack = "global"`, `managed_by = "terra"` (as bootstrap).

## R8 — Plan counts must include imports (spec delta D4)

- **Finding**: `scripts/plan-comment.sh` and `apply.yml` match only `N to add, N to change, N to
  destroy`. An import plan prints `Plan: N to import, 0 to add, …`, so the import count is neither
  shown in bold on the PR nor checked at apply time.
- **Decision**: the counts line becomes `N to import, N to add, N to change, N to destroy`, with
  `0 to import` when the plan has no imports. `apply.yml` requires the typed counts to match all
  four numbers, and its `root` choice gains `global`. bootstrap's behaviour is unchanged apart from
  the extra `0 to import`.
- **Known limitation**: `plan-comment.sh` redacts any attribute named like `content`, so DNS record
  values show as `(redacted)` in PR comments and drift issues. That is kept as defence in depth.
  The resource address names the record, and the owner checks the value in the dashboard.

## R9 — Drift check workflow

- **Decision**: `.github/workflows/drift.yml`, `schedule` weekly (Monday 03:17 UTC, off the hour to
  avoid scheduler congestion) plus `workflow_dispatch`. A matrix of roots, `[global]` for now (prod
  is added by the brief that creates the prod stack). Environment `everyday-plan`, concurrency group
  `tfstate-<root>` shared with plan and apply. It runs `plan -detailed-exitcode -lock-timeout=5m`:
  - exit 0 → the job passes and touches no issue;
  - exit 2 (changes) or exit 1 (error, including an unmanaged-item precondition) → the job builds a
    body with `plan-comment.sh` (or the redacted error output), finds an open issue labelled
    `drift`, and adds a comment to it, or opens one if there is none. Then it **fails**.
- Permissions are `contents: read`, `issues: write`. It uses the `gh` CLI with `GITHUB_TOKEN` and no
  third-party action.
- **Scheduler caveat**: GitHub disables scheduled workflows after 60 days without repository
  activity. The runbook entry tells the owner to re-enable it, and to treat a missing weekly run as
  an incident too.

## R10 — Tests

- `terraform test` with `mock_provider` (`oci`, `cloudflare`, `http`) and `command = plan` for the
  `budget`, `dns` and `domains` modules and for `stacks/global` invariants: exactly one budget,
  amount 20, exactly four alerts with the thresholds above; zones carry `prevent_destroy`; an
  unmanaged record or zone fails the plan; a registrar mismatch fails the plan. `scripts/run-tests.sh`
  also discovers `stacks/*/tests`.

## R11 — Protecting live zones

- `cloudflare_zone` in the `dns` module has `lifecycle { prevent_destroy = true }`. Deleting a zone
  deletes all its records, and the value never needs to vary. Removing a domain later is a
  `removed` block in its own PR.
