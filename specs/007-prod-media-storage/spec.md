# Feature Specification: Prod Media Storage — private S3-compatible file stores for prod and staging

**Feature Branch**: `007-prod-media-storage`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Provide private file storage for the apps through a standard
S3-compatible interface, so app code stays portable. There is one store for prod and one for
staging. Prod and staging each get their own access key that works only on their own store, so
staging can never read, overwrite or delete prod files even though both run on the same servers.
Prod keeps previous versions of changed or deleted files for 30 days, then removes them
automatically, so mistakes are recoverable without growing storage forever. The access keys are
delivered to the configuration tool through the prod secret store, never by hand. A storage alarm
warns at 15 GB of the free 20 GB. Tests and checks after apply prove the stores are private, that
each key is confined to its own store, and that the cleanup rule exists. A public download cache is
out of scope until there is a measured need. The cost is zero."

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (the two stores, prod's version history and its cleanup rule, the storage alarm, the outputs). `bootstrap` gains one rule letting the storage service itself carry out the cleanup rule in the prod compartment (without it the provider refuses the rule), and the prod storage identity loses the right to delete previous versions (FR-007a). Nothing else in bootstrap changes: the two storage identities, their store-confined rights, their access keys and the two prod vault secrets that carry them to pons already exist (spec 001, FR-015, and its clarification on key delivery). `global`, `uat` and `dev` are unchanged. |
| Resources added | In prod: 2 private object storage buckets, `ai-media-prod` (versioning on) and `ai-media-staging` (versioning off); 2 lifecycle policies: on `ai-media-prod`, a rule that deletes previous versions 30 days after they stop being current, and on both stores a rule that abandons uploads left unfinished for 7 days; 1 storage alarm (warning at 15 GiB) on the `prod-alerts` topic; outputs for the store names and the S3-compatible endpoint. In bootstrap: 1 service rule allowing Object Storage to manage objects in the two media stores, for lifecycle. |
| Resources changed | In bootstrap, the `app-storage-prod` policy, in place: it no longer allows deleting previous versions. Otherwise none: the storage identities, their keys and vault secrets (spec 001), pons's read access to those secrets, and prod's service gateway (spec 003) are reused unchanged. |
| Monthly cost | 0 USD. Object Storage is free up to 20 GiB (Oracle's unit for the free allowance) stored across the tenancy (media plus the Terraform state stores) and 50,000 requests a month; the alarm and topic are free. Past 20 GiB or 50,000 requests a month, Oracle charges by use (cents at this scale); the 15 GiB alarm and the tenancy budget's 1 USD alert catch either before it matters. |
| uat test required | No. No server, image, boot step, server module or network rule changes; the servers already reach Oracle services through the service gateway. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The apps get private prod and staging stores behind a standard interface (Priority: P1)

The apps store uploads, media, exports and agent work files in object storage rather than on a
server's disk, so any server can handle any request. The owner gets two private stores in prod's
compartment, `ai-media-prod` and `ai-media-staging`, reached through the standard S3-compatible
interface, so the same app code works later with another S3-compatible store. The store names and
the endpoint are handed to pons as outputs.

**Why this priority**: Every app that keeps files needs a store; without it files land on server
disks and the servers stop being interchangeable.

**Independent Test**: Plan the prod stack and confirm it adds exactly two stores, their cleanup
rules and one alarm, and changes nothing else. After the apply, read both stores back and confirm they
are private, in the prod compartment, on the standard storage tier, with the required tags, and
that the outputs give both names and the endpoint.

**Acceptance Scenarios**:

1. **Given** the prod stack, **When** it is applied, **Then** two stores exist, `ai-media-prod` and
   `ai-media-staging`, in the prod compartment, both private, on the standard storage tier.
2. **Given** the apply finishes, **When** the prod outputs are read, **Then** they give both store
   names and the S3-compatible endpoint, and never an access key.
3. **Given** a prod server, **When** it reaches a store with its environment's key, **Then** it
   gets there through the service gateway, not over the internet.
4. **Given** the stores exist, **When** the plan runs again with no change, **Then** it shows no
   change.

---

### User Story 2 - Staging can never touch prod files (Priority: P1)

Prod and staging run on the same servers, so separation cannot come from the network. Each has its
own access key, and each key works only on its own store: the staging key cannot list, read, write,
overwrite or delete anything in `ai-media-prod`, and the prod key cannot reach `ai-media-staging`.
Neither key can change a store's settings, make a store public, or create a public share link.

**Why this priority**: Separate prod and staging data is a constitutional rule (IV). A staging bug
or test script that deletes "all files" must not be able to delete prod's.

**Independent Test**: After the apply, with the staging key, try to list, read, write and delete
in `ai-media-prod` and confirm each is refused; with the prod key, do the same in
`ai-media-staging`. Confirm each key can write, read and delete a test file in its own store.
Confirm neither key can change a store's visibility or create a share link. The keys are read
from the vault by a machine during the proof; no person sees them.

**Acceptance Scenarios**:

1. **Given** the staging key, **When** it tries to list, read, write, overwrite or delete in
   `ai-media-prod`, **Then** every attempt is refused.
2. **Given** the prod key, **When** it tries the same in `ai-media-staging`, **Then** every attempt
   is refused.
3. **Given** each key, **When** it writes, reads and deletes a test file in its own store, **Then**
   all three succeed.
4. **Given** either key, **When** it tries to change a store's settings, make it public or create
   a share link, **Then** it is refused.

---

### User Story 3 - Nobody on the internet can read the stores (Priority: P1)

Both stores are private. Without a valid key, nothing in them can be listed or read, and no share
link exists.

**Why this priority**: Uploaded files can hold customer data; a public store is the most common
way such data leaks.

**Independent Test**: After the apply, from outside the cloud with no credentials, try to list
each store and to read a known file; confirm both are refused. Read each store's visibility back
and confirm it is private, and confirm no share links exist.

**Acceptance Scenarios**:

1. **Given** no credentials, **When** anyone lists or reads either store, **Then** the request is
   refused.
2. **Given** either store, **When** its visibility is read back, **Then** it is private, and no
   share link exists on it.
3. **Given** the code, **When** the security checks run, **Then** they report no public store.

---

### User Story 4 - Prod mistakes are recoverable for 30 days, then cleaned up (Priority: P1)

When a prod file is overwritten or deleted, the previous version is kept. Thirty days after a
version stops being current, it is removed automatically, so storage does not grow forever. The
owner or pons can restore a previous version inside those 30 days by following the runbook.
Staging keeps no history: it holds test data and its space is better spent on prod's.

**Why this priority**: An app bug or a wrong command that overwrites or deletes prod files must be
recoverable; but unlimited history would eventually fill the free 20 GiB.

**Independent Test**: After the apply, read `ai-media-prod`'s settings back and confirm version
history is on and a cleanup rule removes previous versions after 30 days. With the prod key,
write a test file, overwrite it, delete it, and confirm both earlier versions are still listed and
the first can be restored. Confirm `ai-media-staging` has version history off.

**Acceptance Scenarios**:

1. **Given** `ai-media-prod`, **When** its settings are read, **Then** version history is on, one
   enabled rule deletes previous versions 30 days after they stop being current, and one abandons
   uploads left unfinished for 7 days.
2. **Given** a prod file is overwritten or deleted, **When** its versions are listed, **Then** the
   earlier version is still there and can be restored.
3. **Given** a previous version older than 30 days, **When** the provider's cleanup runs, **Then**
   that version is removed; current files are never removed by the rule.
4. **Given** `ai-media-staging`, **When** its settings are read, **Then** version history is off
   and its only cleanup rule abandons uploads left unfinished for 7 days.
5. **Given** the prod key, **When** it tries to delete a previous version, **Then** it is refused,
   while deleting the current file succeeds and keeps the previous version.
6. **Given** a plan that would turn off version history on `ai-media-prod`, delete either store, or
   remove the cleanup rule, **When** it runs on a pull request, **Then** a test fails, and a
   deletion is also blocked by the `allow-destroy` guard unless labelled.

---

### User Story 5 - Keys reach pons through the prod vault, never by hand (Priority: P1)

The two access keys are made by bootstrap and stored in the prod vault as `pons-media-prod-s3` and
`pons-media-staging-s3`, each with its endpoint and store name. pons reads them with its own
identity and configures the apps. No person types, copies or reads a key, and neither appears in
outputs, plans, pull-request comments or logs.

**Why this priority**: A key a person handles ends up in a chat, a laptop or a commit.

**Independent Test**: After the apply, confirm both vault secrets exist and each names the store
this brief just created; confirm pons can read both and that no server, uat or dev identity can.
Confirm no plan, comment, output or log line shows a key.

**Acceptance Scenarios**:

1. **Given** the prod vault, **When** its secrets are listed, **Then** `pons-media-prod-s3` and
   `pons-media-staging-s3` exist and each names its own store and the endpoint.
2. **Given** pons's identity, **When** it reads either secret, **Then** it succeeds; **Given** a
   server, or a uat or dev identity, **When** it tries, **Then** it is refused.
3. **Given** the plan, its pull-request comment, the outputs and the CI logs, **When** they are
   read, **Then** no access key appears in any of them.
4. **Given** a key must be rotated (yearly or on suspected exposure), **When** the owner follows
   the runbook, **Then** a new key replaces it in the vault and the old one is revoked, without a
   code change and without a person seeing it.

---

### User Story 6 - The owner is warned before the free storage runs out (Priority: P2)

The free allowance is 20 GiB across the whole tenancy, media and Terraform state together, and
prod's kept versions count towards it. An alarm emails the owner when the media stores together
pass 15 GiB, early enough to clean up or record a decision to pay. The state stores are tiny and
already have their own alarms.

**Why this priority**: Passing 20 GiB starts charges rather than breaking anything, and filling
15 GiB takes time; the alarm must exist from day one (constitution X), yet it matters later than
the stores.

**Independent Test**: After the apply, list prod's alarms and confirm one storage alarm at 15 GiB,
severity warning, sending to `prod-alerts`, naming its runbook entry. Tests on the planned
configuration assert the threshold, what it counts and the destination.

**Acceptance Scenarios**:

1. **Given** the stores exist, **When** prod's alarms are listed, **Then** one storage alarm
   watches total stored data in the prod compartment with a 15 GiB threshold, severity "warning", and the `prod-alerts`
   topic.
2. **Given** total stored data passes 15 GiB, **When** the alarm fires, **Then** the owner gets an
   email and the runbook entry says what to do (find what grew, clean up, shorten history, or
   record a decision to pay).

---

### User Story 7 - Tests prove the guards without touching the cloud (Priority: P1)

Automated tests on every pull request prove that both stores are private, that prod has version
history and the 30-day version rule, that staging has neither, that both abandon unfinished
uploads after 7 days, that the alarm is at 15 GiB, that no
key is an output, and that the required tags are present.

**Why this priority**: These settings will be revisited for years; tests stop a careless edit from
making a store public or dropping prod's history.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, make a
store public, turn off prod's history, change or remove the cleanup rule, or remove a tag; confirm
each makes a test fail.

**Acceptance Scenarios**:

1. **Given** the prod stack and its storage module, **When** the tests run, **Then** they assert
   each guard above, with mocked providers and plans only.
2. **Given** any of those guards is removed, **When** the tests run, **Then** at least one fails
   naming the guard.

---

### Edge Cases

- **A store with the same name already exists** (store names are unique in the tenancy's
  namespace): the apply fails at creation; the owner adopts it with an `import` block if it is
  ours (constitution I), or a new name is chosen in its own change.
- **A leaked prod key**: it can overwrite and delete current files, but not previous versions:
  deleting a version is a separate right, which the prod key does not have (FR-007a, plan research
  R4). So for 30 days every change a stolen key makes can be undone. The response is the rotation
  runbook first (constitution VII); protection beyond 30 days is backups to R2 by pons, not this
  brief.
- **Removing a version early on purpose** (a file that must be erased now, for example on a
  customer's request): the app cannot do it with its key; the owner does it with an owner
  credential by following the runbook. Otherwise it goes after 30 days.
- **A large file overwritten many times in prod**: each previous version counts until its 30 days
  pass, so storage can spike; the 15 GiB alarm catches it, and the runbook says how to remove old
  versions early.
- **The cleanup service is not allowed to act**: without its service rule the provider refuses the
  cleanup rule and the apply fails visibly; the bootstrap rule ships first, in this brief.
- **More than 50,000 requests in a month**: Oracle charges per request past the free allowance;
  the tenancy budget's 1 USD alert is the guard. A request alarm is not added until there is a
  measured need.
- **Deleting a store**: a non-empty store cannot be deleted, and any plan that deletes one is
  blocked by `allow-destroy` (constitution VI); the PR must state the migration and rollback.
- **Uploads of incomplete multipart files**: they are abandoned after 7 days (FR-010a). Until
  then their parts count against the free 20 GiB but not in the alarm's metric.
- **Someone asks for public file links**: out of scope. Apps hand out time-limited signed links
  made with their key; a public download cache through Cloudflare waits for a measured need, in
  its own brief.
- **A store or setting is changed by hand in the console**: it is drift, caught by the weekly
  drift check, and an incident (constitution I).

## Requirements *(mandatory)*

### Functional Requirements

**The stores**

- **FR-001**: The prod stack MUST create two object storage buckets, `ai-media-prod` and
  `ai-media-staging`, in the prod compartment, through a storage module (constitution V) that
  takes the environment name as an input, configures no providers, and is reusable.
- **FR-002**: Both stores MUST be private: no public read or list, and terra MUST create no share
  links (pre-authenticated requests) on them.
- **FR-003**: Both stores MUST use the standard storage tier, with automatic tiering off.
  Replication, object events and other provider-only features MUST NOT be enabled (constitution
  IX).
- **FR-004**: Apps MUST reach the stores through the standard S3-compatible interface; the prod
  stack MUST output both store names and the S3-compatible endpoint. No output MAY carry a key.
- **FR-005**: Servers MUST reach the stores through prod's existing service gateway; this brief
  MUST NOT add an internet path.

**Separation of prod and staging**

- **FR-006**: The prod key MUST work only on `ai-media-prod` and the staging key only on
  `ai-media-staging`; each MUST be refused every list, read, write, overwrite and delete on the
  other store. These rights exist already (spec 001, FR-015) and MUST NOT be widened.
- **FR-007**: Neither key MAY change a store's settings, make a store public or create a share
  link.
- **FR-007a**: The prod key MUST NOT be able to delete previous versions in `ai-media-prod`; only
  the cleanup rule and the owner remove them. Deleting a current file (which keeps its previous
  version) stays allowed. This narrows the prod storage identity's existing rights in bootstrap.

**Version history and cleanup**

- **FR-008**: `ai-media-prod` MUST keep previous versions of overwritten and deleted files.
- **FR-009**: `ai-media-prod` MUST have one enabled cleanup rule that deletes previous versions 30
  days after they stop being current; the number of days MUST be one validated input. The rule
  MUST NOT delete current files.
- **FR-010**: `ai-media-staging` MUST keep no previous versions; its only cleanup rule MUST be the
  one in FR-010a.
- **FR-010a**: Both stores MUST abandon uploads left unfinished for 7 days. Oracle's storage metric
  does not count their parts, so the alarm cannot see them (plan research R5).
- **FR-011**: Bootstrap MUST allow the storage service to carry out cleanup rules on the two media
  stores in the prod compartment, and nowhere else.
- **FR-012**: A plan that deletes either store MUST be blocked by the existing `allow-destroy`
  guard; this brief MUST NOT weaken it.

**Key delivery**

- **FR-013**: The two keys MUST reach pons only through the prod vault secrets
  `pons-media-prod-s3` and `pons-media-staging-s3` made by bootstrap (spec 001), each naming its own
  store and the endpoint. No person types, copies or reads a key, and no key is an input, a tfvars
  value or a GitHub secret.
- **FR-014**: No key MAY appear in plans, pull-request comments, outputs or CI logs.
- **FR-015**: Key rotation MUST be possible without a code change and without a person seeing the
  key; the steps MUST be in `docs/runbook.md`.

**Alerting (same change)**

- **FR-016**: One storage alarm MUST fire when total stored data in the prod compartment (both
  stores, including prod's kept versions, and any bucket added there later) passes 15 GiB, severity
  "warning", sending to `prod-alerts`. The Terraform state stores, a few megabytes in another
  compartment, are not counted: each already has its own storage alarm at 1 GiB (spec 001), so
  their worst case before an alarm is about 3 GiB, which the 5 GiB margin to 20 GiB covers.
- **FR-017**: The alarm MUST name its entry in `docs/runbook.md`, and the runbook MUST gain entries
  for the storage alarm, restoring a previous prod version, removing old versions early, and key
  rotation.

**Tags, tests and proofs**

- **FR-018**: Both stores and the alarm MUST carry `env = "prod"`, `role = "media"`,
  `stack = "prod"` and `managed_by = "terra"`; each store also says which app environment it serves
  (prod or staging).
- **FR-019**: Plan-only tests with mocked providers MUST assert: both stores private; standard tier
  with tiering off; prod history on; the 30-day version rule on prod only; the 7-day
  unfinished-upload rule on both; staging history off;
  alarm at 15 GiB to `prod-alerts`; no key in any output; required tags.
- **FR-020**: After the apply, proofs recorded in `docs/proofs/` MUST show: both stores private and
  unreadable without credentials; each key confined to its own store (list, read, write, delete
  refused on the other); neither key can make a store public or create a share link; the prod key
  cannot delete a previous version; prod history
  on with the cleanup rule read back; a previous version restored. The keys MUST be used by a
  machine during the proofs; no person sees them. This also closes spec 001's deferred proof of
  store-to-store denial.
- **FR-021**: The build guide MUST be updated where this brief differs from it: the storage
  identities and keys are made by bootstrap, one per environment, and delivered through the prod
  vault rather than as a sensitive output; the `storage` module makes stores only.

### Key Entities

- **Media store**: a private object storage bucket in prod; attributes: name, app environment
  served (prod or staging), visibility (private), tier (standard), version history, cleanup rule,
  tags.
- **Cleanup rule**: on `ai-media-prod` only; deletes previous versions after 30 days.
- **Storage key**: an S3-compatible access key of a storage identity, one per store, made by
  bootstrap; confined to its store; delivered through a prod vault secret read by pons.
- **Storage alarm**: watches total stored data; threshold 15 GiB, severity warning, destination
  `prod-alerts`, runbook entry.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the apply, the prod plan shows 0 changes and the weekly drift check stays
  empty.
- **SC-002**: 100% of cross-store attempts (each key against the other store: list, read, write,
  delete) are refused, and 100% of same-store attempts succeed.
- **SC-003**: 100% of attempts to list or read either store without credentials are refused.
- **SC-004**: A prod file overwritten or deleted can be restored for 30 days, and previous
  versions older than 30 days are gone within a few days of passing that age.
- **SC-005**: Access keys are seen by 0 people: they appear in 0 plans, comments, outputs or log
  lines.
- **SC-006**: The owner is emailed within one alarm interval of total stored data passing 15 GiB.
- **SC-007**: The monthly bill for this brief is 0 USD on the next invoice.
- **SC-008**: Each guard in FR-019, when removed on a scratch branch, makes at least one test fail.

## Assumptions

- The two storage identities, their store-confined rights, their keys and the vault secrets
  `pons-media-prod-s3` / `pons-media-staging-s3` exist from spec 001 and already name these two
  stores; pons may already read both. Until the stores exist, the keys work on nothing.
- The everyday prod credential already manages object storage, alarms and topics in prod (spec
  001), so the only bootstrap change is the storage service's cleanup rule; its apply is an owner
  step, like the others.
- "The free 20 GiB" is Oracle's tenancy-wide Always Free allowance, shared with the Terraform state
  stores, which are a few megabytes and alarmed separately; kept previous versions count towards
  it.
- Prod's network already routes Oracle services through its service gateway (spec 003).
- Staging holds test data only, so it keeps no history; losing a staging file is acceptable.
- Apps share files with users through time-limited signed links made with their own key, which need
  no share link created by terra and no public store.
- The provider's stored-bytes metric is available to OCI alarms and can be summed across buckets;
  the exact metric and how often it reports are settled in the plan.
- Backups of media to R2, if wanted, are pons's job and a separate decision.
