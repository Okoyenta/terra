# Feature Specification: Alert Mail — a way for production monitoring to email the owner

**Feature Branch**: `012-alert-mail`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Give the monitoring on our production servers a way to send alert emails
to the owner. Set up a mail-sending service with one approved sender address, used for alerts only, and
the domain records that prove our mail is genuine so that alerts do not land in spam. The domain already
receives mail through another provider, and that must keep working unchanged. The sending credential can
do nothing except send mail from that address. It reaches our server-configuration repository only
through the production secret store and never appears in code, logs or outputs. The owner is warned
before any sending limit is reached, if the provider allows it. Done means: a test alert reaches the
owner's inbox and passes the sender checks; mail sent to the domain still arrives as before; the
credential is refused for anything other than sending; other environments cannot read it; and it can be
rotated by following the written steps. Customer email and login email are not part of this. The
expected monthly cost must be stated and should be zero."

## Terms

- **Sender address**: the one address alerts are sent from, on a subdomain used only for alerts.
- **Sending credential**: the user name and password with which monitoring hands mail to the service.
- **Sender checks**: the three standard tests a receiving provider applies: the sending server is
  allowed (SPF), the message is signed by the domain (DKIM), and both agree with the visible sender
  (DMARC).
- **pons**: our server-configuration repository, which installs and configures the monitoring.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `bootstrap` (the sending identity, its credential, the vault secret, and pons's right to read it), `global` (the sending domain, the sender address and the domain records, created in the prod compartment), `prod` (the alarms). `uat` and `dev` are unchanged. Split settled by the plan (research R2). |
| Resources added | 1 sending domain (a subdomain) and 1 approved sender address; its sender-check records; 1 identity that can only send, with 1 credential; 1 secret in the production vault; alarms for sending volume and undelivered mail; runbook entries. |
| Resources changed | The list of production secrets pons may read gains one name. No existing domain record changes. |
| Monthly cost | **0 USD expected.** Oracle's mail service, the candidate, includes 3,000 emails a month free; alerts to one person should stay far below that. Mail beyond it is charged per email, so a runaway could add spend; FR-014 warns first and the tenancy budget alerts at 1 USD. |
| uat test required | No. No server, image, boot step, server module or network rule changes. If the plan finds that a network rule must change, this becomes yes. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - An alert reaches the owner's inbox (Priority: P1)

Something breaks on a production server. Monitoring sends an email from the sender address, and it
arrives in the owner's inbox, not in spam.

**Why this priority**: This is the reason for the feature. Without it, a full disk or a failed backup
shows only on a dashboard nobody is looking at.

**Independent Test**: From a production server, send a test alert with the sending credential. Find it
in the owner's inbox and read the sender-check results in its headers.

**Acceptance Scenarios**:

1. **Given** the service is set up, **When** a test alert is sent from a production server, **Then** it
   arrives in the owner's inbox, not in spam, within 5 minutes.
2. **Given** that message, **When** its headers are read, **Then** SPF, DKIM and DMARC each show a pass.
3. **Given** a message that claims to come from the alert subdomain but was not sent through our
   service, **When** a receiving provider checks it, **Then** our published records tell it to reject
   the message.

---

### User Story 2 - The domain's existing mail is untouched (Priority: P1)

People keep writing to addresses on `appliedintelligent.com`, and their mail arrives as it does today.

**Why this priority**: The domain is live, and a mistake in its mail records loses mail silently.

**Independent Test**: Compare the domain's existing mail records before and after the change, and send
a message from an outside account to a domain address before and after.

**Acceptance Scenarios**:

1. **Given** the planned change, **When** the owner reviews it, **Then** it only adds records under the
   alert subdomain, and changes or removes none that exist.
2. **Given** the change is applied, **When** the domain's receiving, SPF and DKIM records are looked up
   publicly, **Then** the answers are identical to those before.
3. **Given** the change is applied, **When** an outside account writes to a domain address, **Then** the
   message arrives as before.

---

### User Story 3 - A leaked credential can do almost nothing (Priority: P1)

Someone obtains the sending credential. They can send mail from the one alert address and nothing else.

**Why this priority**: The credential sits on a server, so it must be assumed that it can leak.

**Independent Test**: With the sending credential, send from the approved address (accepted), then from
another address (refused). List the identity's sign-in methods: there is no other.

**Acceptance Scenarios**:

1. **Given** the credential, **When** it sends from any address other than the approved one, **Then** it
   is refused, including other addresses on the alert subdomain.
2. **Given** the sending identity, **When** its sign-in methods are listed, **Then** it has no console
   password, key or token, so its mail password opens neither the console nor the management interface.
3. **Given** the sending identity, **When** its rights are reviewed, **Then** it holds no other kind of
   credential and cannot add senders, read secrets or see any other resource.

---

### User Story 4 - pons receives the credential through the production vault only (Priority: P1)

pons reads the credential from the production vault with its production identity and configures
monitoring. Nobody copies it by hand, and no other environment can read it.

**Why this priority**: The constitution (VII, VIII) allows no other route.

**Independent Test**: Read the secret with each identity and compare the result with the list of who
may read it. Search the repository, outputs and workflow logs for the value.

**Acceptance Scenarios**:

1. **Given** pons's production identity, **When** it reads the secret, **Then** it gets everything
   needed to send: server name, port, user name, password and sender address.
2. **Given** pons's test and development identity, or a uat or dev server, **When** it reads the secret,
   **Then** it is refused.
3. **Given** a production server's own identity, **When** it reads the secret, **Then** it is refused;
   servers read only their own secrets.
4. **Given** the code, plans, workflow logs and outputs, **When** they are searched for the password,
   **Then** it is not found. Outputs give at most the secret's id.

---

### User Story 5 - The owner is told when alert mail is at risk (Priority: P2)

The owner is warned when sending runs high enough to threaten the free allowance or a limit, and when
alert mail cannot be delivered. These warnings do not travel by the mail service they are about.

**Why this priority**: Alerts that stop arriving look the same as nothing being wrong.

**Independent Test**: Lower the volume threshold in a reviewed test, or send enough test mail to cross
it, and confirm that the warning arrives by the existing alarm route.

**Acceptance Scenarios**:

1. **Given** normal sending, **When** 80 emails have been sent within 24 hours, **Then** the owner gets a
   warning that names its severity and runbook entry.
2. **Given** an alert email that bounces or that the service refuses to deliver, **When** the service
   reports it, **Then** the owner is alerted by the existing alarm route.
3. **Given** either alarm, **When** the cause ends, **Then** the alarm clears without a change here.

---

### User Story 6 - The credential can be rotated by following written steps (Priority: P2)

The owner replaces the credential yearly, or at once after a suspected leak, by following the runbook.

**Why this priority**: Rotation is rare but must work on the day it is needed.

**Independent Test**: Follow the steps once, from start to finish, using nothing but the runbook.

**Acceptance Scenarios**:

1. **Given** a routine rotation, **When** the steps are followed, **Then** the old credential keeps
   working until a test alert sent with the new one has arrived, so no alert is lost.
2. **Given** a finished rotation, **When** the old credential is used, **Then** it is refused.
3. **Given** a suspected leak, **When** the owner follows the steps for it, **Then** the old credential is
   withdrawn in the same apply that creates the new one, with no overlap, and the steps say that alert mail stops until pons has the new one.
4. **Given** a rotation, **When** it is done, **Then** no code changed and the secret keeps its name and id.

### Edge Cases

- **The mail service is down, or the credential is wrong**: email alerts cannot arrive, and nothing sent
  by that route can say so. terra's own alarms and the outside heartbeat use other routes. Failed
  sending is for monitoring itself to report through another route, which is pons's work.
- **Mail is accepted, then filed as spam**: no alarm can see this. The sender checks make it unlikely;
  the runbook covers alerts that stop arriving. A regular test alert would close the gap, and is
  recommended to pons.
- **The owner's address bounces once**: the service may stop sending to it from then on. The undelivered
  alarm reports it, and the runbook says how to lift the block.
- **An alert storm**: one fault raises hundreds of alerts. The volume warning comes first. Grouping and
  repeat limits are pons's.
- **The credential leaks**: whoever holds it can write to anyone as the alert address until it is
  rotated. That cannot be prevented with a send-only credential; the volume warning helps to spot it.
- **The owner's address forwards mail**: forwarding can break the allowed-server check. The signature
  must still pass, and the test is made against the mailbox where the owner reads alerts.
- **Someone replies to an alert**: the alert subdomain receives no mail, so the reply bounces. Accepted.
- **The records are published but not yet visible**: sending waits until the service reports the domain
  as verified.
- **A sender-check record is changed or removed by hand**: the weekly drift check reports it.

## Requirements *(mandatory)*

### Functional Requirements

**Sending**

- **FR-001**: There MUST be one mail-sending service with exactly one approved sender address, used only
  for production alerts.
- **FR-002**: The sender address MUST be on a subdomain of `appliedintelligent.com` that is used for
  nothing else and receives no mail.
- **FR-003**: Records for SPF, DKIM and DMARC MUST be published for that subdomain, so that alert mail
  passes all three. The DMARC record MUST tell receivers to reject mail that fails.
- **FR-004**: Production servers MUST be able to reach the service over an encrypted connection, through
  their existing outbound path, with no inbound rule added.

**Existing mail**

- **FR-005**: No existing record of `appliedintelligent.com` may be changed, replaced or removed, and no
  second SPF record may be added to a name that has one.
- **FR-006**: The domain's mail records and the arrival of an outside test message MUST be recorded before
  and after the change.

**Credential**

- **FR-007**: The credential MUST belong to a dedicated identity whose only right is to send from the
  approved address. Every other type of credential MUST be disabled for that identity, and mail
  credentials MUST stay disabled for every other identity terra manages.
- **FR-008**: The credential MUST be delivered only as a secret in the production vault, named with the
  `pons-` prefix, with the server name, port, user name, password and sender address.
- **FR-009**: Only pons's production identity MUST gain the right to read that secret. pons's test and
  development identity and every server identity MUST be refused.
- **FR-010**: The password MUST NOT appear in code, variable files, plans, logs or outputs. Outputs MAY
  give the secret's id. It may be present in private state, as other generated credentials are.
- **FR-011**: The credential MUST be replaceable without a code change, and a routine rotation MUST allow
  the old and new credentials to work side by side.

**Warnings and instructions**

- **FR-012**: All alarms in this feature MUST reach the owner by the existing production alarm route, not
  by the mail service, and MUST each carry a severity and a `docs/runbook.md` entry.
- **FR-013**: The owner MUST be alerted when alert mail bounces or is refused delivery, if the provider
  reports it.
- **FR-014**: The owner MUST be warned when 80 emails have been sent within 24 hours, if the provider
  reports volume. At that rate a 31-day month stays under 2,500 emails, so the 3,000 free emails
  cannot be used up without a warning. If a provider limit is lower, the threshold MUST be at most 80%
  of it. If the provider cannot count over 24 hours, the limit MUST be 5 emails in an hour, which keeps
  an unwarned month under 3,000.
- **FR-015**: If the provider cannot support FR-013 or FR-014, the plan MUST say so and the runbook MUST
  say how to check by hand.
- **FR-016**: `docs/runbook.md` MUST cover: rotating the credential (routine and after a leak), alerts
  that stop arriving, high sending volume, and lifting a block on the owner's address.
- **FR-017**: The contract with pons and the list of vault secrets MUST describe the new secret, its
  fields, its reader, and what pons must do after a rotation.

**Proof and cost**

- **FR-018**: Automated tests that need no cloud access MUST fail if the sending identity gains another
  right or credential type, if a second sender is added, if the password reaches an output, or if pons's
  test and development identity gains the secret.
- **FR-019**: A dated proof record MUST show the result of every acceptance scenario in User Stories 1 to
  4, and one completed rotation. No secret value may be printed.
- **FR-020**: The expected monthly cost MUST be 0 USD and MUST be stated in each pull request.

### Key Entities

- **Alert subdomain**: the name alert mail is sent from, with its own sender-check records, separate from
  the domain's existing mail.
- **Sender address**: the only address the service accepts mail from.
- **Sending identity**: holds the sending credential and the single right to send.
- **Alert mail secret**: the production vault entry that carries the credential and connection details to
  pons.
- **Alarms**: sending volume (warning) and undelivered alert mail.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 3 of 3 test alerts sent from a production server reach the owner's inbox, not spam, within
  5 minutes, and each passes all 3 sender checks.
- **SC-002**: 0 existing domain records change, and a message from outside to a domain address arrives
  both before and after.
- **SC-003**: The credential sends from 1 address; 100% of the other senders tried are refused. The identity
  holds 0 means of reaching the console or the management interface.
- **SC-004**: Of all pons and server identities, exactly 1 can read the secret: pons's production identity.
- **SC-005**: The password appears 0 times in the repository, plans, logs and outputs.
- **SC-006**: The owner receives a warning before 100% of the free monthly allowance is used.
- **SC-007**: A routine rotation is completed from the runbook alone in under 30 minutes, with no alert
  lost and no code changed.
- **SC-008**: The monthly cost is 0 USD.

## Assumptions

- **Provider**: Oracle's own mail service is the natural choice, since it needs no new account or
  supplier. Its documentation, read 2026-12-14, gives 3,000 free emails a month and, for a Pay As You Go
  account like ours, a limit of 50,000 a day. The plan must confirm the account's actual limits, the
  price beyond the free emails, whether any recipient is allowed, and which volume and delivery figures
  can raise an alarm; these were not confirmed.
- **Recipient**: the owner's existing alert address, the one terra's alarms already use. Who receives
  alerts is set in monitoring, by pons; the service does not restrict recipients.
- **Subdomain**: sending from a subdomain follows the brief, because the main domain already has an SPF
  record and a name may have only one. The plan picks the names.
- The existing rule that no identity terra manages may hold mail credentials is relaxed for this one
  identity only.
- Monitoring is not installed yet, so the proof sends test alerts by hand from a production server, using
  the secret's contents without printing them. pons repeats the test with real monitoring.
- Staging runs on the production servers and is watched by the same monitoring, so it needs no sender of
  its own.
- Owner steps: the applies, the mailbox checks, the first rotation, and the proof record.

## Dependencies

- The production vault and pons's split identities (specs 001 and 011).
- The managed domain and its weekly drift check (spec 002).
- The production alarm route and servers (spec 004).
- Linked pons work: configuring monitoring to use the secret, alert grouping, a regular test alert, and
  reporting failed sending through another route.

## Out of Scope

- Email to customers and login email.
- Monitoring software, its alert rules and its recipients (pons).
- Receiving mail on the alert subdomain, and any change to how the domain receives mail today.
- Sending from uat or dev.
- Moving terra's own alarms, which keep their present route.
