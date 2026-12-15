# Feature Specification: Backup Heartbeats — outside checks that notice when a backup job stops

**Feature Branch**: `013-backup-heartbeats`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Alert the owner from outside our servers when a scheduled backup job
stops reporting success. Each of these has its own outside check: the nightly backups of the
production and staging main databases, the nightly backups of the production and staging AI
databases, the weekly settings export, and the monthly restore drill. Each check expects a signal on
its job's own schedule, with a grace period that avoids false alarms on a slow run, and emails the
owner when the signal is missing. Each starts switched off and can be switched on by itself once its
job is running, without changing its address. The addresses are treated as secrets: they reach our
server-configuration repository only through the production secret store and never appear in
outputs, plans or logs. Every alert names written instructions. Done means: a signal sent to each
check is recorded; a missed signal sends an email within the grace period; checks that are switched
off stay silent; no address appears in any plan or log; and the total stays within the provider's
free allowance of ten. The backup jobs themselves are not part of this. The cost is zero."

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (six outside checks, the six vault secrets that carry their addresses, the outputs giving the secrets' ids, one switch per check). `bootstrap` only adds the six secret names to those pons may read in the prod vault. `global`, `uat` and `dev` are unchanged. |
| Resources added | In prod: 6 outside heartbeat checks on the existing outside-monitoring service (Better Stack, the same account as spec 009's heartbeat), each created switched off; 6 secrets in `prod-vault`, one per check; the outputs giving their ids; `docs/runbook.md` entries for the alerts; a pons contract `docs/pons/backup-heartbeats.md`. |
| Resources changed | In bootstrap, the pons read rule for prod vault secrets, in place: it also names the six new secrets. Nothing else. |
| Monthly cost | 0 USD. The outside-monitoring free plan includes 10 heartbeats; 1 is in use (spec 009), this adds 6, total 7. Six more vault secrets stay within OCI's free vault allowance. |
| uat test required | No. No server, image, boot step, server module or network rule changes; the jobs reach the service over prod's existing outbound path. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The owner is told when a nightly database backup stops (Priority: P1)

Oracle refuses backups on the free MySQL system, so pons's nightly copies to R2 are the only real
backups of the main database; the AI database has no other backup either. The usual way to lose data
is to find, on the day it is needed, that the job stopped months ago. Each of the four nightly backup
jobs (production main database, staging main database, production AI database, staging AI database)
has its own outside check. The job sends a signal after each successful run; when a night passes
without one, plus a grace period for a slow run, the owner gets an email.

**Why this priority**: A dead backup job cannot report its own death, and a check inside our own
monitoring would die with it, because the backup jobs and the monitoring share `workers`. The
production backups are the only copy of data that cannot be recreated.

**Independent Test**: Plan the prod stack and confirm it adds the four nightly checks with their
secrets and outputs, and changes nothing else. After the apply and switch-on of one check, send one
signal, wait past the period plus grace without another, and confirm the owner receives an email.

**Acceptance Scenarios**:

1. **Given** the prod stack, **When** it is applied, **Then** four nightly checks exist on the
   outside monitoring service, each expecting one signal per day.
2. **Given** a nightly check is switched on and its job signals every night, **When** a night's
   signal does not arrive, **Then** the owner is emailed once the period plus grace has passed since
   the last signal, and not before.
3. **Given** a nightly run that finishes late but within the grace period, **When** its signal
   arrives, **Then** no alert is raised.
4. **Given** a check that has alerted, **When** its job signals again, **Then** the alert resolves
   without any change in terra.

---

### User Story 2 - The owner is told when the weekly settings export or the monthly restore drill stops (Priority: P1)

The weekly settings export and the monthly restore drill each have their own outside check on their
own schedule. The restore drill is what proves the backups can actually be restored; if it silently
stops, the backups are unproven again.

**Why this priority**: A backup that has never been restored is a hope, not a backup; and a settings
export that stopped is discovered only when a rebuild needs it.

**Independent Test**: After the apply, read both checks back and confirm the export check expects one
signal per week and the drill check one per month, each with its grace.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the settings-export check is read back, **Then** it expects a signal
   every 7 days with its grace.
2. **Given** the apply, **When** the restore-drill check is read back, **Then** it expects a signal
   once a month with its grace, so that months of 28 to 31 days never raise a false alarm.
3. **Given** either check is switched on, **When** its signal is missing past the period plus grace,
   **Then** the owner is emailed.

---

### User Story 3 - Checks stay silent until their job runs, and each is switched on by itself (Priority: P1)

The backup jobs do not exist yet; pons builds them later, possibly one at a time. A check whose job
does not run yet would alert at once and keep alerting. Every check is therefore created switched
off, and each has its own switch, so the owner turns on a check only once its own job sends signals,
through a small reviewed change.

**Why this priority**: An alarm that fires from day one teaches the owner to ignore it; and switching
all six together would force waiting for the slowest job or accepting false alarms.

**Independent Test**: After the apply, with no signals sent, wait longer than a day and confirm no
email reached the owner. In a plan-only test, switch on one check and confirm the plan changes only
that check, in place, with its address unchanged.

**Acceptance Scenarios**:

1. **Given** the first apply, **When** it finishes, **Then** all six checks are switched off.
2. **Given** a switched-off check and no signals, **When** any length of time passes, **Then** no
   alert is raised.
3. **Given** a switched-off check, **When** a signal arrives, **Then** the service records it, so the
   owner can see the job working before switching the check on.
4. **Given** all six are off, **When** one check's switch is set to on, **Then** the plan updates only
   that check, in place, destroys or replaces nothing, and its address is unchanged.
5. **Given** a switched-on check, **When** someone pauses it by hand on the service, **Then** the next
   prod plan or weekly drift check shows the difference.

---

### User Story 4 - The addresses reach pons through the prod vault, never by hand (Priority: P1)

Each check's address is a credential: whoever holds it can send a signal and so fake a successful
backup. terra writes each address to the prod vault as its own secret, outputs only the secrets' ids,
and pons reads the values with its production credential to configure the jobs.

**Why this priority**: The constitution (VIII) allows handover only through tags, outputs and vault
secrets, and never a credential in an output or a log.

**Independent Test**: After the apply, confirm each secret exists in `prod-vault` with its check's
current address; that the production pons identity can read them and that the uat/dev pons identity
and the server identities cannot; and that no output, plan or CI log contains an address.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the prod outputs are read, **Then** they give the six secrets' ids
   and never an address.
2. **Given** the production pons credential, **When** it reads any of the six secrets, **Then** it
   gets that check's address.
3. **Given** a server's identity or the uat/dev pons identity, **When** it tries to read one,
   **Then** it is refused.
4. **Given** a plan or apply log in CI, **When** it is searched for any address, **Then** none is
   found.
5. **Given** a check is replaced and gets a new address, **When** the apply finishes, **Then** its
   secret's current version holds the new address and the secret's id is unchanged.

---

### User Story 5 - Every alert says what to do (Priority: P2)

Each alert email names its severity and a `docs/runbook.md` entry that says what the missing signal
means, where to look first, and which pons job to fix.

**Why this priority**: An alert at 06:00 that names no instructions wastes the time it was meant to
save; but the checks protect data even before the runbook is polished.

**Independent Test**: Read each check back and confirm its name carries a severity, a runbook entry
that exists in `docs/runbook.md`, and the tag marker.

**Acceptance Scenarios**:

1. **Given** any of the six checks, **When** its settings are read back, **Then** its name carries
   its severity, its runbook entry and the tag marker (`managed_by=terra`, `env=prod`, `stack=prod`,
   `role=backup`).
2. **Given** the runbook entry a check names, **When** it is opened, **Then** it covers what the
   silence means, first checks, switching on, and replacing a leaked or lost address.

---

### User Story 6 - Tests prove the settings without touching the outside service (Priority: P2)

Plan-only tests with mocked providers prove each check's period and grace, that each is off unless
its own switch is on, that each name carries severity and runbook entry, and that no address is
output.

**Why this priority**: The settings are the feature; a test that fails when someone shortens a grace
or drops a switch catches it before review.

**Independent Test**: Run the repository's test script and confirm the new tests pass without cloud
credentials, and fail when a guarded setting is changed.

**Acceptance Scenarios**:

1. **Given** the tests, **When** they run, **Then** they need no cloud credentials and pass.
2. **Given** a change to any check's period or grace, or a switch defaulting to on, **When** the
   tests run, **Then** they fail.
3. **Given** an output that carries any check's address, **When** the address guard runs, **Then** it
   fails.

---

### Edge Cases

- **`workers` dies overnight.** The backup jobs and the monitoring go with it; the monitoring
  heartbeat (spec 009) alerts within minutes, and each backup check alerts once its own grace passes.
  Both are expected.
- **A job runs but fails.** It must not send its success signal, so its check alerts as if the job
  had not run. Signalling only on success is pons's contract.
- **A slow night.** A run that finishes within the grace raises nothing; one that finishes later
  alerts and then resolves when its signal arrives.
- **A job runs twice in one day** (a manual rerun). Harmless: the extra signal just restarts the wait.
- **A job's schedule moves.** Moving the run time within the grace needs no terra change; a different
  cadence (for example twice a day, or fortnightly) needs a terra change to that check.
- **Switched on before its job signals.** It alerts after one period plus grace. The runbook says to
  check for recorded signals before switching on.
- **Short months.** The drill check's period and grace cover any month from 28 to 31 days.
- **Planned pause of a job** (maintenance, migration). Pause that check on the service for the window
  or switch it off by a change; a hand pause shows as drift and is undone by the next prod apply.
- **A check is deleted by hand.** The next prod plan or drift check recreates it with a new address;
  its secret gets a new version and pons must re-read it (runbook).
- **An address leaks.** Treat as a credential leak: replace that check (new address, new secret
  version), then pons re-reads it. The other five are untouched.
- **The outside-monitoring service is down.** No backup alerts during its outage; accepted, since it
  does not depend on our servers.
- **The free allowance.** After this change 7 of 10 heartbeats are used, leaving 3 (for example for
  future billing backups). Any later brief that adds one must count against 10.
- **Uat and dev.** They hold no data worth backing up and get no backup checks.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The prod stack MUST create exactly six heartbeat checks on the outside monitoring
  service, one each for: the production main database backup, the staging main database backup, the
  production AI database backup, the staging AI database backup, the settings export, and the restore
  drill.
- **FR-002**: Each check MUST expect a signal on its job's cadence and alert only once its period plus
  grace has passed since the last signal:

  | Check | Expected cadence | Grace (alert after) |
  |---|---|---|
  | Production main database backup | every 24 hours | 6 hours (30 h of silence) |
  | Staging main database backup | every 24 hours | 6 hours (30 h) |
  | Production AI database backup | every 24 hours | 6 hours (30 h) |
  | Staging AI database backup | every 24 hours | 6 hours (30 h) |
  | Settings export | every 7 days | 1 day (8 days) |
  | Restore drill | every 31 days | 2 days (33 days) |

- **FR-003**: Each check MUST notify the owner by email only, as spec 009's heartbeat does; no paid
  channel.
- **FR-004**: Each check MUST be created switched off, controlled by its own prod setting whose
  default is off.
- **FR-005**: Switching one check on or off MUST change only that check's paused state, in place,
  without changing its address or any other check.
- **FR-006**: Each check's name MUST carry its severity, its `docs/runbook.md` entry and the tag
  marker (`managed_by=terra`, `env=prod`, `stack=prod`, `role=backup`), because the service has no
  severity or tag fields. Severity: CRITICAL for the production main and AI database backups;
  WARNING for the staging backups, the settings export and the restore drill.
- **FR-007**: `docs/runbook.md` MUST gain entries for these alerts covering, per job: what the silence
  means, first checks (is `workers` up, did the job run and fail, can it reach the service, is it
  using the current address), switching on, pausing for maintenance, and replacing a leaked or lost
  address; each points to the pons job that needs fixing.
- **FR-008**: Each check's address MUST be written by the prod stack to `prod-vault` as its own
  `pons-*` secret, and a new secret version MUST be written whenever that address changes.
- **FR-009**: The prod stack MUST output each secret's id and MUST NOT output, log or otherwise
  expose any address; the existing address guard MUST cover the new checks.
- **FR-010**: Bootstrap MUST let the production pons identity read the six secrets, in the same
  change; servers and the uat/dev pons identity MUST NOT be able to read them. The scope proof's list
  of production pons secrets MUST include them.
- **FR-011**: The vault-secrets contract (spec 001) MUST list the six secrets with their writer (prod
  stack) and reader (pons).
- **FR-012**: A pons contract `docs/pons/backup-heartbeats.md` MUST state which secret belongs to
  which job, that a job signals only after a successful run, the expected cadence and grace of each,
  and what to do after an address is replaced.
- **FR-013**: The weekly drift check of prod MUST show a check changed, paused or removed by hand.
- **FR-014**: Plan-only tests with mocked providers MUST cover FR-002, FR-004, FR-005, FR-006 and
  FR-009.
- **FR-015**: The total heartbeats on the outside-monitoring account MUST stay at or below the free
  allowance of 10.
- **FR-016**: The change MUST add no spend.

### Key Entities

- **Backup check**: one outside heartbeat per job. Attributes: the job it watches, name (carrying
  severity, runbook entry and tag marker), expected cadence, grace, owner email notification, on or
  off. Its address is the credential the job sends its success signal to.
- **Backup check secret** (one per check, in `prod-vault`): holds that check's current address.
  Written by the prod stack, read by pons; its id is a prod output.
- **Switch**: one prod setting per check, default off, that turns that check on.
- **Backup job** (pons, out of scope): the nightly dump, weekly export or monthly drill that sends the
  signal after success.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For each of the six checks, a signal sent to it is recorded by the service (6 of 6).
- **SC-002**: With a check on, the owner is emailed within its period plus grace (plus the service's
  checking delay of a few minutes) after the last signal in 100% of tested silences, and never for a
  run that finishes within the grace.
- **SC-003**: A switched-off check sends 0 emails, however long it stays silent.
- **SC-004**: Switching one check on is a one-line change whose plan shows 1 resource updated in
  place and 0 added, replaced or destroyed.
- **SC-005**: The live addresses appear in 0 outputs, plan logs or apply logs; pons obtains each from
  the vault with no human copying it. (A plan that replaces a check shows its old address, which that
  apply retires, as for spec 009.)
- **SC-006**: The outside-monitoring account holds at most 10 heartbeats (7 after this change).
- **SC-007**: Monthly cost stays 0 USD.
- **SC-008**: A plan with no change shows no change.

## Assumptions

- The jobs and their cadences come from pons's plan (brainstorm 13): four nightly database dumps,
  a weekly settings export and a monthly restore drill. A nightly job's run time may shift within the
  grace without a terra change.
- "Within the grace period" in the brief means: once the period plus grace has passed since the last
  signal, the email follows within the service's checking delay. The grace values in FR-002 are
  defaults sized for a slow run; `/speckit-clarify` or the plan may tune them.
- "Main database" is the MySQL HeatWave system (spec 006); production and staging are separate
  databases in it. "AI database" is the small PostgreSQL that pons runs on `workers`.
- The outside-monitoring service is Better Stack on its free plan, the same account and provider
  token prod already uses (specs 004 and 009); spec 009's heartbeat module is reused. The plan must
  confirm the service accepts a period as long as 31 days; if it does not, the drill check needs a
  different design and this spec is revisited before tasks.
- One vault secret per check, matching the existing pattern (one credential, one secret), so one leak
  or replacement touches one job.
- The production `pons` identity (spec 011) already reads named `pons-*` secrets in `prod-vault`; this
  change only adds names to that list.
- Prod's existing outbound path lets the jobs reach the service; no network change is needed.
- Owner steps: the bootstrap apply (pons read rule), the prod apply, the proofs
  (`docs/proofs/0013-backup-heartbeats.md`), and later one switch-on change per check as each job
  starts sending signals.

## Out of Scope

- The backup jobs, the settings export and the restore drill themselves (pons brief 5).
- Checking what is inside a backup, or that a restore is correct (the drill's job).
- Heartbeats for future billing backups or other jobs (later briefs, within the 3 left).
- Any backup check for uat or dev.
