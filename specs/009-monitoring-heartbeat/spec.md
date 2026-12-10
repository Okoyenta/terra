# Feature Specification: Monitoring Heartbeat — an outside check that notices when monitoring goes silent

**Feature Branch**: `009-monitoring-heartbeat`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Provide an outside heartbeat check that alerts the owner when the
self-hosted monitoring system stops reporting, because a monitoring system cannot warn about its own
failure. It expects a signal every minute and alerts after 5 minutes of silence. It is created
paused, so it does not raise false alarms before the monitoring system is installed, and it is
switched on by a small follow-up change once signals arrive. Its address is delivered to the
configuration tool through the prod secret store. A public status page is out of scope until there
are users. The cost is zero."

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (the heartbeat, the vault secret that carries its address, the output giving the secret's id, the switch that turns it on). `bootstrap` only adds `pons-betterstack-heartbeat` to the names of prod vault secrets pons may read (the vault-secrets contract of spec 001 already reserves the name for this brief). `global`, `uat` and `dev` are unchanged. |
| Resources added | In prod: 1 outside heartbeat check on the existing outside-monitoring service (Better Stack, the same account as the paused site monitors of spec 004), created paused; 1 secret `pons-betterstack-heartbeat` in `prod-vault` holding the heartbeat's address; 1 output giving that secret's id; 1 `docs/runbook.md` entry for the heartbeat's alert. |
| Resources changed | In bootstrap, the pons read rule for prod vault secrets, in place: it also names `pons-betterstack-heartbeat`. Nothing else. |
| Monthly cost | 0 USD. The outside-monitoring free plan includes 10 heartbeats, of which none are in use; one vault secret is within OCI's free vault allowance (the prod vault already holds others at no charge). |
| uat test required | No. No server, image, boot step, server module or network rule changes; the heartbeat is reached over the servers' existing outbound path. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The owner is told when monitoring itself goes silent (Priority: P1)

The self-hosted monitoring system (installed by pons on the `workers` server) raises every other
alert. If it dies, or the server it runs on dies, every alert goes quiet at once and the owner sees
nothing wrong. An outside check, run by a service that does not depend on our servers, expects a
signal from the monitoring system every minute. After 5 minutes without one, it alerts the owner.

**Why this priority**: A monitoring system cannot warn about its own failure; without an outside
check, the worst outage (everything down) is the one that raises no alert. The constitution (X)
requires this heartbeat whenever the monitoring stack exists.

**Independent Test**: Plan the prod stack and confirm it adds exactly one heartbeat, one vault
secret and one output, and changes nothing else. After the apply, read the heartbeat back and
confirm it expects a signal every minute, alerts after 5 minutes of silence, notifies the owner,
names its severity and runbook entry, and is paused.

**Acceptance Scenarios**:

1. **Given** the prod stack, **When** it is applied, **Then** one heartbeat exists on the outside
   monitoring service, expecting a signal every 60 seconds.
2. **Given** the heartbeat is switched on and signals arrive every minute, **When** they stop,
   **Then** the owner is alerted once 5 minutes have passed since the last signal, and not before.
3. **Given** the heartbeat is switched on and has alerted, **When** signals resume, **Then** the
   alert resolves without any change in terra.
4. **Given** the heartbeat, **When** its settings are read back, **Then** it names its severity
   (CRITICAL), its `docs/runbook.md` entry and the tag marker (`managed_by=terra`, `env=prod`,
   `stack=prod`), as the site monitors do.
5. **Given** the heartbeat exists, **When** the plan runs again with no change, **Then** it shows
   no change.

---

### User Story 2 - No false alarms before monitoring is installed (Priority: P1)

The monitoring system does not exist yet; pons installs it later. Until then nothing sends
signals, so an active heartbeat would alert at once and keep alerting. The heartbeat is therefore
created paused: it exists, its address can be handed over, but it raises nothing.

**Why this priority**: An alarm that fires from day one teaches the owner to ignore it, which
defeats its purpose.

**Independent Test**: After the apply, with no signals ever sent, wait longer than 5 minutes and
confirm no alert reached the owner and the heartbeat reads back as paused.

**Acceptance Scenarios**:

1. **Given** the first apply of this change, **When** it finishes, **Then** the heartbeat is paused.
2. **Given** the paused heartbeat and no signals, **When** any length of time passes, **Then** no
   alert is raised.
3. **Given** the paused heartbeat, **When** signals arrive, **Then** the service records them, so
   the owner can see signals arriving before switching it on.

---

### User Story 3 - A small follow-up change switches it on (Priority: P1)

Once pons has installed the monitoring system and the heartbeat shows signals arriving, the owner
switches it on with a one-line change to prod (one setting from off to on), reviewed and applied
through the normal pipeline. Switching it on changes nothing else.

**Why this priority**: Without a deliberate, recorded switch-on, the heartbeat could stay paused
forever and protect nothing.

**Independent Test**: In a plan-only test, flip the setting and confirm the plan changes only the
heartbeat's paused state, in place. After the real follow-up apply, stop signals for over 5 minutes
(or wait for a natural gap) and confirm the owner is alerted; resume them and confirm it resolves.

**Acceptance Scenarios**:

1. **Given** the heartbeat is paused, **When** the switch is set to on, **Then** the plan updates
   only the heartbeat, in place, and destroys or replaces nothing.
2. **Given** the switch is on, **When** the plan runs, **Then** the heartbeat's address is unchanged,
   so pons needs no change.
3. **Given** the switch is on, **When** someone pauses the heartbeat by hand on the service,
   **Then** the next prod plan or weekly drift check shows the difference.

---

### User Story 4 - The address reaches pons through the prod vault, never by hand (Priority: P1)

The heartbeat's address is a credential: whoever holds it can send signals and so keep the
heartbeat quiet while monitoring is down. terra writes it to the prod vault as
`pons-betterstack-heartbeat`, outputs only the secret's id, and pons reads the value with its own
credential to configure the monitoring system.

**Why this priority**: The constitution (VIII) allows handover only through tags, outputs and
vault secrets, and never a credential in an output or a log.

**Independent Test**: After the apply, confirm the secret exists in `prod-vault` with the
heartbeat's current address, that pons's identity can read it and the server identities cannot,
and that no output, plan or CI log contains the address.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the prod outputs are read, **Then** they give the secret's id and
   never the address.
2. **Given** pons's credential, **When** it reads `pons-betterstack-heartbeat`, **Then** it gets the
   address.
3. **Given** a server's identity, **When** it tries to read `pons-betterstack-heartbeat`, **Then**
   it is refused (servers read only `server-*` secrets, spec 006).
4. **Given** a plan or apply log in CI, **When** it is searched for the address, **Then** it is not
   found.
5. **Given** the heartbeat is replaced and gets a new address, **When** the apply finishes,
   **Then** the secret's current version holds the new address and the id is unchanged.

---

### User Story 5 - Tests prove the settings without touching the outside service (Priority: P1)

Plan-only tests with mocked providers prove the heartbeat's settings: a 60-second period, an alert
after 5 minutes of silence, paused unless switched on, severity and runbook entry in its name, the
address written to the vault and never output.

**Why this priority**: The settings are the feature; a test that fails when someone changes the
period or drops the pause catches the mistake before review.

**Independent Test**: Run the repository's test script; confirm the heartbeat tests pass, and that
each fails when its guarded setting is changed.

**Acceptance Scenarios**:

1. **Given** the tests, **When** they run, **Then** they need no cloud credentials and pass.
2. **Given** a change that sets the period other than 60 seconds, or a total silence before alert
   other than 5 minutes, **When** the tests run, **Then** they fail.
3. **Given** the switch left at its default, **When** the tests run, **Then** they show the
   heartbeat paused.

---

### Edge Cases

- **The `workers` server dies.** The monitoring system goes with it; signals stop and the heartbeat
  alerts. This is the case the feature exists for.
- **The outside-monitoring service is down.** No heartbeat alerts are possible during its outage;
  accepted, since it is independent of our servers and its outage does not coincide with ours by
  cause.
- **Switched on before signals arrive.** It alerts within 5 minutes. The runbook entry says to
  check that signals are arriving before switching on, and to switch it off again if it was early.
- **Signals arrive while paused.** Harmless: recorded, nothing raised.
- **Short gaps under 5 minutes** (monitoring restart, server reboot) raise nothing.
- **Planned maintenance of the monitoring system** longer than 5 minutes alerts; the runbook entry
  says to pause it on the service for the window or accept the alert. A hand pause shows in the
  next plan as drift and is undone by the next apply.
- **The heartbeat is deleted by hand.** The next prod plan or drift check recreates it with a new
  address, the secret gets a new version, and pons must re-read it (runbook entry).
- **The address leaks.** Treat as a credential leak: replace the heartbeat (new address, new secret
  version), then pons re-reads it.
- **The free plan limit.** One of 10 heartbeats; nothing else uses one yet. The backup heartbeat
  mentioned in spec 008 is pons's concern and, if it uses this service, counts towards the same 10.
- **Uat and dev.** They have no monitoring system of their own and get no heartbeat.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The prod stack MUST create exactly one heartbeat on the outside monitoring service
  for the self-hosted monitoring system.
- **FR-002**: The heartbeat MUST expect a signal every 60 seconds and MUST alert when 5 minutes
  have passed since the last signal.
- **FR-003**: The heartbeat MUST notify the owner by email, as the site monitors do.
- **FR-004**: The heartbeat MUST be created paused, controlled by a single prod setting whose
  default is off.
- **FR-005**: Switching the setting on MUST change only the heartbeat's paused state, in place,
  without changing its address.
- **FR-006**: The heartbeat's name MUST carry its severity (CRITICAL), its `docs/runbook.md` entry
  and the tag marker (`managed_by=terra`, `env=prod`, `stack=prod`, `role=monitoring`), because the
  service has no severity or tag fields (as for the site monitors of spec 004).
- **FR-007**: `docs/runbook.md` MUST gain an entry for the heartbeat alert covering: what silence
  means, first checks (is `workers` up, is the monitoring system running, can it reach the
  service), switching on, pausing for maintenance, and replacing a leaked or lost address.
- **FR-008**: The heartbeat's address MUST be written by the prod stack to `prod-vault` as the
  secret `pons-betterstack-heartbeat`, and a new secret version MUST be written whenever the
  address changes.
- **FR-009**: The prod stack MUST output the secret's id and MUST NOT output, log or otherwise
  expose the address; any value holding it MUST be marked sensitive.
- **FR-010**: Bootstrap MUST let pons read `pons-betterstack-heartbeat`, in the same change, and
  servers MUST NOT be able to read it.
- **FR-011**: The vault-secrets contract (spec 001) MUST list the new secret with its writer
  (prod stack) and reader (pons).
- **FR-012**: The weekly drift check of prod MUST show a heartbeat changed or removed by hand.
- **FR-013**: Plan-only tests with mocked providers MUST cover FR-002, FR-004, FR-005, FR-006 and
  FR-009.
- **FR-014**: No public status page is created.
- **FR-015**: The change MUST add no spend.

### Key Entities

- **Heartbeat**: the outside check. Attributes: name (carrying severity, runbook entry and tag
  marker), expected signal period (60 s), silence before alert (5 min in total), owner email
  notification, paused or on. Its address is the credential the monitoring system sends signals to.
- **Heartbeat secret** (`pons-betterstack-heartbeat` in `prod-vault`): holds the current address.
  Written by the prod stack, read by pons; its id is a prod output.
- **Switch-on setting**: one prod setting, default off, that turns the heartbeat on.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With the heartbeat on, the owner is alerted within 6 minutes of the monitoring
  system's last signal in 100% of tested silences (5 minutes of silence plus the service's checking
  delay), and never for a gap under 5 minutes.
- **SC-002**: From creation until switch-on, the owner receives 0 heartbeat alerts.
- **SC-003**: The switch-on follow-up is a one-line change whose plan shows 1 resource updated in
  place and 0 added, replaced or destroyed.
- **SC-004**: The live heartbeat address appears in 0 outputs, plan logs or apply logs; pons
  obtains it from the vault with no human copying it. (A plan that replaces the heartbeat shows the
  old address, which that apply retires; research R2.)
- **SC-005**: Monthly cost stays 0 USD.
- **SC-006**: A plan with no change shows no change.

## Assumptions

- "Alerts after 5 minutes of silence" means 5 minutes in total since the last signal (a one-minute
  period plus the remaining grace), not a 5-minute grace on top of the period. The build guide's
  "5-minute grace" wording predates this; the plan settles how the service's period and grace add up.
- The outside-monitoring service is Better Stack on its free plan, the same account and provider
  token that prod already uses for the paused site monitors (spec 004); no new account or provider.
- The monitoring system that sends the signals is Alertmanager, installed and configured by pons
  on `workers`; sending signals is pons's work (the linked pons change), not terra's.
- The heartbeat's address can be read from the service by terra after creation and written to the
  vault in the same apply; the plan confirms this from the provider's documentation.
- pons already has a credential that reads named `pons-*` secrets in `prod-vault` (spec 001); this
  change only adds one name to that list.
- Prod's existing outbound path (NAT gateway, spec 003) lets `workers` reach the service; no
  network change is needed.
- Owner steps: the bootstrap apply (pons read rule), the prod apply, the proofs
  (`docs/proofs/0009-monitoring-heartbeat.md`), and later the switch-on follow-up once pons sends
  signals.

## Out of Scope

- A public status page (deferred until there are users).
- Alertmanager and monitoring configuration (pons).
- Heartbeats for backups or other jobs (pons, if wanted).
- Any heartbeat for uat or dev.
