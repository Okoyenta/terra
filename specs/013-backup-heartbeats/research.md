# Research: Backup Heartbeats (spec 013)

Sources: Better Stack's heartbeat API pages (`/docs/uptime/api/create-a-hearbeat/`,
`/docs/uptime/api/heartbeats/`), its cron and heartbeat guide (`/docs/uptime/cron-and-heartbeat-monitor/`),
the provider's `docs/resources/betteruptime_heartbeat.md` and `internal/provider/resource_heartbeat.go`
on `master` (read 2026-12-15), and spec 009's research, which this builds on. Items marked **verify**
are confirmed at the first apply, each with a fallback.

## R1 — A 31-day period is accepted

- **Finding**: the create API says of `period`: "How often the heartbeat expects a request, in
  seconds. At least `30` and less than a year." Of `grace`: "At least `0` and less than a year." The
  provider has no validator on either (`// TODO: ValidateDiagFunc`). There is no "month" unit; values
  are whole seconds.
- **Decision**: the restore drill uses `period = 2678400` (31 days) and `grace = 172800` (2 days),
  so the alert comes 33 days after the last signal. That covers any month from 28 to 31 days with a
  run up to 2 days late. The spec's stop condition (revisit if a month is refused) does not trigger.
- **verify**: the apply creates the drill check with these values; quickstart §2 reads them back.
  **Outcome** (2026-12-15, apply run 49539035146): created; the API accepted 2678400 s.
  Fallback: if the API refuses, the drill check uses the largest accepted period and the spec is
  revisited before PR 2 merges (the apply fails, so nothing half-made stays).
- **Module bound**: `modules/heartbeat` gains a validation that `alert_after_seconds` (and so period
  and grace) is under 365 days, so a wrong value fails at plan, not at apply.

## R2 — Periods and graces

| Check | period | grace | alert after | Why this grace |
|---|---|---|---|---|
| 4 nightly backups | 86400 (24 h) | 21600 (6 h) | 30 h | A dump that runs at night and finishes by morning is never late; 6 h absorbs a slow run, a retry or a rerun, and still alerts the same day. |
| Settings export | 604800 (7 d) | 86400 (1 d) | 8 d | A weekly job one day late is still the same week. |
| Restore drill | 2678400 (31 d) | 172800 (2 d) | 33 d | See R1. |

The module keeps spec 009's interface: `period_seconds` and `alert_after_seconds`, with grace their
difference, so the spec's "alert after" numbers are the numbers in code.

## R3 — One module call per check, from one map

- **Decision**: reuse `modules/heartbeat` unchanged except for R1's bound. New
  `stacks/prod/backup-heartbeats.tf` holds a `locals` map of the six checks (key → name, severity,
  period, alert after, secret name) and one `module "backup_heartbeat"` with `for_each` over it.
  Addresses are `module.backup_heartbeat["<key>"]`; the keys are fixed and never renamed (renaming
  would replace the check and change its address; a `moved` block would be needed).
- **Keys**: `mysql_prod`, `mysql_staging`, `postgres_prod`, `postgres_staging`, `settings_export`,
  `restore_drill` (underscores, matching Terraform's identifier style).
- **Alternatives**: six hand-written module blocks (rejected: six copies of the same wiring); a new
  `backup-heartbeats` module wrapping six heartbeats (rejected: the heartbeat module already does the
  one job; a wrapper adds a layer for no gain).

## R4 — One switch per check

- **Decision**: one prod variable `backup_heartbeats_enabled`, a `map(bool)` keyed by check, default
  `{}` (all off), with a `validation` that every key is one of the six. Switching one on is one line
  in `stacks/prod/variables.tf`'s default (as `monitoring_heartbeat_enabled` is). A misspelt key
  fails the plan, so a switch cannot silently miss its check.
- **Rejected at implementation: an object with optional attributes**
  (`object({ mysql_prod = optional(bool, false), ... })`). The plan assumed a misspelt attribute would
  be a type error. Tested on Terraform 1.15 (2026-12-15): conversion silently **drops** an unknown
  attribute, so `{ mysql_prd = true }` plans cleanly with every check still paused. The map plus
  validation refuses it (test `backup_switch_typo_refused`).
- **Why not a list of names**: equivalent with a validation; the map reads as one switch per check
  (FR-004) and leaves room to write `false` explicitly when switching one off.
- **Effect**: `enabled = lookup(var.backup_heartbeats_enabled, each.key, false)` → `paused = !enabled`.
  Switching one changes only that heartbeat's `paused`, in place (spec 009 R3), and no address (FR-005).

## R5 — Severity, runbook entry and name

- **Decision**: one runbook entry, `backup-silent`, with one row per job (what it backs up, the pons
  job, the R2 store it writes to, first checks). Six near-identical entries would differ only in the
  job name; the check's name already says which job.
- **Names** (module pattern `"<severity> <runbook> <name> <tag marker>"`, tags `role=backup`):

  | Key | Name |
  |---|---|
  | mysql_prod | `CRITICAL backup-silent prod mysql backup managed_by=terra env=prod stack=prod role=backup` |
  | mysql_staging | `WARNING backup-silent staging mysql backup …` |
  | postgres_prod | `CRITICAL backup-silent prod postgres backup …` |
  | postgres_staging | `WARNING backup-silent staging postgres backup …` |
  | settings_export | `WARNING backup-silent settings export …` |
  | restore_drill | `WARNING backup-silent restore drill …` |

  `env=prod` in the marker is the environment the check lives in; "staging" in the name is the
  Compose project whose data is backed up (staging is not separate infrastructure).
- **Severity**: production data cannot be recreated, so its backups are CRITICAL. Staging data,
  the settings export (the settings live in git and in the running system) and the drill (a missed
  drill leaves backups unproven, not lost) are WARNING. Better Stack sends the same email for both;
  the word in the subject is what differs.

## R6 — Secrets and names

- **Decision**: one secret per check, `{"url"}` like spec 009:
  `pons-betterstack-backup-mysql-prod`, `pons-betterstack-backup-mysql-staging`,
  `pons-betterstack-backup-postgres-prod`, `pons-betterstack-backup-postgres-staging`,
  `pons-betterstack-settings-export`, `pons-betterstack-restore-drill`.
  The `pons-betterstack-` prefix groups them with the monitoring heartbeat's secret.
- **Why not one secret with all six**: one leak or replacement would touch every job, and pons would
  hand all six addresses to every job. One each matches the existing pattern.
- **Readers**: the six names join the default of `pons_secret_names` in bootstrap (PR 1) and
  `pons_prod_secrets` in `scripts/scope-proof.sh` (the test `scope-proof-pons.test.sh` compares them).
  Servers read only `server-*` (spec 006); `pons-uat-dev` reads nothing in `prod-vault` (spec 011).
- **Writer**: the everyday prod credential already writes secrets in `prod-vault`. No new right.

## R7 — Keeping addresses out of outputs, plans and logs

- As spec 009 R2: `url` is not marked sensitive by the provider. It is never an output; it goes into
  the vault inside `sensitive(...)`. On create the plan shows `(known after apply)`; on a switch-on
  (in-place update) unchanged attributes are hidden. A replacement prints the **old** address, which
  the same apply retires.
- `scripts/tests/heartbeat-address.test.sh` already scans every output block in `stacks/prod/*.tf`
  and `modules/heartbeat/*.tf` for `.url` or a whole heartbeat. It also gets a check that no output
  carries a whole `module.backup_heartbeat` / `module.monitoring_heartbeat` (the module's outputs
  hold no address today, but a future module output might).
- The prod output is `backup_heartbeat_secret_ids`: a map key → secret OCID.

## R8 — The free allowance of 10

- **Finding**: the free plan includes 10 heartbeats. In use: 1 (spec 009). This adds 6: total 7.
  Site monitors are monitors, not heartbeats, and do not count.
- **Decision**: prod variable `betterstack_free_heartbeats` (number, default 10, validated 1–100)
  and a `precondition` on the `backup_heartbeat_secret_ids` output:
  `1 + length(local.backup_heartbeats) <= var.betterstack_free_heartbeats`. A later change that
  pushes past 10 fails the plan, not the invoice. (A `check` block only warns; an output precondition
  fails the plan and needs no extra resource.)

## R9 — Signals, failures and paused checks

- **Success signal**: a request to the address; the job sends it only after a successful run (pons
  contract).
- **`/fail`**: Better Stack's guide documents appending `/fail` to report a failure explicitly. It
  does not say whether that alerts at once. Decision: the pons contract allows it (and recommends it)
  but terra promises nothing about its timing; the guaranteed alert is the silent one. **verify** in
  the proof by sending one `/fail` to a switched-on staging check and recording when the email came.
- **Paused**: "A paused heartbeat doesn't notify you about downtime." Whether a paused heartbeat
  records signals is still undocumented (spec 009 R3, its proof row 4 still open). Spec 013 US3
  scenario 3 depends on it. **verify** with one request per check after the apply; fallback as
  spec 009: pons confirms HTTP 200 from its job and the owner switches on during a watched first run.

## R10 — Order of changes

1. **PR 1 bootstrap**: `pons_secret_names` +6, `scope-proof.sh` +6, vault-secrets contract +6 rows,
   bootstrap test. Plan: 1 policy updated in place. Harmless before the secrets exist.
2. **PR 2 prod**: the module bound, the six checks (all off), six secrets, the switch variable, the
   allowance variable, the output, tests, runbook `backup-silent`, `docs/pons/backup-heartbeats.md`,
   guide and CLAUDE.md. Plan: 12 to add, 0 to change, 0 to destroy.
3. **PR 3…8, later**: one per job, linked to the pons change that makes it signal; each sets one key
   to `true`. Plan: 1 to change. Several may share a PR if their jobs start together.

## R11 — Credential, drift, cost

- The existing `BETTERUPTIME_API_TOKEN` created spec 009's heartbeat (its R8 outcome); nothing new.
- `drift.yml` already plans prod weekly; `paused` is set explicitly, so a hand pause shows.
- Better Stack free plan, email only; six vault secrets in a software vault are free. **0 USD.**
