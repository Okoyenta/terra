# Feature Specification: App Image Registry — a private home for built app images

**Feature Branch**: `015-app-image-registry`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "Create a private place to store the built images of our apps, so that our
app repository can publish them and our production servers can fetch them. Each app has its own private
space, and adding one is a small reviewed change. Two separate credentials exist: one can only publish,
and is given to the app repository's release job; the other can only fetch, and reaches our
server-configuration repository through the production secret store. Neither can do the other's job or
anything else in our account. Old images are cleaned up automatically, but an image that staging or
production is running, or could roll back to, is never removed, however long ago it was last fetched.
The owner is warned before storage leaves the free allowance. Done means: the publishing credential can
publish and is refused elsewhere; the fetching credential can fetch from a production server and is
refused when it tries to publish or delete; anonymous access is refused; the clean-up rule is shown to
keep images in use; and both credentials can be rotated by following written steps. Building and running
images are not part of this. The expected monthly cost must be stated and should be zero."

## Clarifications

### Session 2026-12-15

- Q: How does the clean-up know which versions staging or production runs or could roll back to? → A:
  By deploy labels plus a count. The release process moves four reserved deploy labels (`prod`,
  `prod-previous`, `staging`, `staging-previous`) onto the versions in use and their rollback targets;
  versions carrying one are never removed. The newest 5 versions of each app are also always kept,
  whatever their labels.
- Q: Do uat servers fetch images too? → A: No. Only production servers fetch; uat and dev get no
  fetching credential.

## Terms

- **Image**: a built, runnable package of one app, as produced by the app repository.
- **Version**: one published image of an app, identified by a label (for example a release number) and
  by its exact content fingerprint. pons runs a version by its fingerprint.
- **App space**: the private place that holds every version of one app. There is one per app.
- **Registry**: all the app spaces together, in the production part of the account.
- **Publishing credential**: the one used by fabrica's release job to add versions.
- **Fetching credential**: the one used by the production servers, through pons, to download versions.
- **Deploy label**: one of four reserved labels, `prod`, `prod-previous`, `staging` and
  `staging-previous`, that the release process moves onto the version each environment runs and the one
  it would roll back to.
- **Kept version**: a version that the clean-up must never remove (FR-011).
- **fabrica**: our app repository, which builds and publishes images. **pons**: our server-configuration
  repository, which logs the servers in and runs the images.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `bootstrap` (the two identities, their credentials, the vault secrets, pons's right to read the fetching one, and the narrow exception to the rule that no identity holds this kind of token). `prod` (the app spaces, the clean-up rule, the storage warning, the outputs). `global`, `uat` and `dev` are unchanged. Split settled by the plan. |
| Resources added | One private app space per app listed in code, starting with one for pons's test image; the clean-up rule; 1 publishing identity and 1 fetching identity, each with one credential; 1 secret in the production vault for the fetching credential (`pons-` prefix) and 1 place the owner reads the publishing credential from; a storage warning; runbook entries; a pons contract page. |
| Resources changed | The list of production secrets pons may read gains one name. Nothing else changes. |
| Monthly cost | **0 USD expected.** Oracle charges nothing for the registry itself; stored images are billed as standard object storage (Oracle's product page, read 2026-12-15). They are therefore assumed to share the account's 20 GiB free object storage with the media stores and the state stores, so FR-015 warns on the combined total. The 500 GB figure in pons's guide appears to be a trial-period allowance and is not relied on. Fetches from servers in the same region are assumed free. The plan must confirm all three. |
| uat test required | No. No server, image, boot step, server module or network rule changes; servers already reach Oracle services through the service gateway. If the plan finds a network rule must change, this becomes yes. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - fabrica's release job publishes a version (Priority: P1)

fabrica builds an app and its release job publishes the image to that app's space with the publishing
credential. The version is then there, private, ready to be fetched.

**Why this priority**: Nothing else in this feature has a purpose until a version can be published.

**Independent Test**: With the publishing credential, publish a small test image to pons's test app
space, then list the space and find the version by its label and fingerprint.

**Acceptance Scenarios**:

1. **Given** the publishing credential, **When** it publishes a version to an app space listed in code,
   **Then** the version is stored and listed with its label and fingerprint.
2. **Given** the publishing credential, **When** it publishes to an app name that is not listed in code,
   **Then** it is refused and no new app space appears.
3. **Given** a version already published under a release label, **When** anything tries to publish
   different content under the same label, **Then** it is refused, so a release label always means the
   same image. Only the four deploy labels may move (FR-005).
4. **Given** the publishing credential, **When** fabrica's release job moves a deploy label onto an
   existing version, **Then** the label moves and the version's content is unchanged.
5. **Given** the publishing credential, **When** it tries to delete a version, change an app space's
   settings or the clean-up rule, or reach anything outside the app spaces, **Then** it is refused.

---

### User Story 2 - A production server fetches a version through pons (Priority: P1)

pons reads the fetching credential from the production vault, logs a production server in to the
registry and downloads the exact version it is told to run.

**Why this priority**: This is the other half of the reason for the registry.

**Independent Test**: On a production server, read the secret with pons's production identity, log in
and fetch the test version by its fingerprint, without printing the credential.

**Acceptance Scenarios**:

1. **Given** pons's production identity, **When** it reads the fetching secret, **Then** it gets
   everything needed to log in: the registry address, the user name and the credential.
2. **Given** the fetching credential on a production server, **When** it fetches a version by label or
   by fingerprint, **Then** the download succeeds, through the server's existing path to Oracle services.
3. **Given** the fetching credential, **When** it tries to publish, overwrite, relabel or delete a
   version, or change any setting, **Then** it is refused.
4. **Given** the fetching credential, **When** it tries to reach anything other than the app spaces,
   **Then** it is refused.

---

### User Story 3 - A leaked credential gives little away (Priority: P1)

The publishing credential sits where app code runs; the fetching one sits on production servers. If
either leaks, it must not give the other's power, nor any other power in the account.

**Why this priority**: Both credentials live in places that must be assumed to leak one day. A leaked
publishing credential must not let anyone read a server; a leaked fetching credential must not let
anyone change what a server will run.

**Independent Test**: List each identity's sign-in methods and rights, and try every forbidden action
from User Stories 1 and 2 with the other credential.

**Acceptance Scenarios**:

1. **Given** either identity, **When** its sign-in methods are listed, **Then** it holds exactly the one
   credential type the registry needs, and no console password, key or other token.
2. **Given** either credential, **When** it is used against the account's management interface,
   **Then** it opens nothing.
3. **Given** pons's test and development identity, a server identity, or any uat or dev server, **When**
   it reads the fetching secret, **Then** it is refused.
4. **Given** pons or any server, **When** it tries to read the publishing credential, **Then** it is
   refused.
5. **Given** the code, plans, workflow logs and outputs, **When** they are searched for either
   credential, **Then** neither is found. Outputs give at most a secret's id.

---

### User Story 4 - Nobody without a credential can see the registry (Priority: P1)

Every app space is private. Without a credential, nothing can be listed or fetched.

**Why this priority**: Images contain the apps' code; a public space would publish it.

**Independent Test**: From outside the cloud, with no credential, try to list an app space and fetch the
test version; read each space's visibility back.

**Acceptance Scenarios**:

1. **Given** no credential, **When** anyone lists or fetches from any app space, **Then** the request is
   refused.
2. **Given** any app space, **When** its visibility is read back, **Then** it is private.
3. **Given** a change that would make an app space public, **When** the checks run on the pull request,
   **Then** they fail.

---

### User Story 5 - Old versions go, versions in use stay (Priority: P1)

Versions that nobody runs or could roll back to are removed automatically, so storage stays inside the
free allowance. A version that staging or production runs, or could roll back to, is never removed, even
if it was fetched once months ago and the server has run it ever since.

**Why this priority**: A server fetches a version once and may run it for months. If that version is
removed, rebuilding or replacing the server fails at the worst moment. pons's guide proposed keeping
only what was fetched in the last 90 days, which fails exactly this case.

**Independent Test**: In pons's test app space, publish more versions than the rule keeps, put the
`prod` and `prod-previous` deploy labels on two of the oldest, publish further versions so those two
fall outside the newest 5, let the clean-up run, and list what remains.

**Acceptance Scenarios**:

1. **Given** a version carrying a deploy label and last fetched long ago, **When** the clean-up runs,
   **Then** that version stays, however many newer versions exist.
2. **Given** the newest 5 versions of an app, **When** the clean-up runs, **Then** they all stay, with
   or without a deploy label.
3. **Given** versions that carry no deploy label and are not among the newest 5, **When** the clean-up
   runs, **Then** they are removed once older than the period the plan sets, together with leftover
   unlabelled image parts.
4. **Given** a change that would loosen the rule below what FR-011 keeps, or remove it, **When** the
   checks run on the pull request, **Then** they fail.

---

### User Story 6 - Adding an app is one small reviewed change (Priority: P2)

When fabrica gains an app, the owner adds one entry to a list in code. The pull request's plan shows one
new private app space and nothing else; once applied, both credentials work on it with no other change.

**Why this priority**: Apps will be added regularly, and the step must be too small to get wrong.

**Independent Test**: Add a second entry on a branch and read the plan.

**Acceptance Scenarios**:

1. **Given** a new entry in the app list, **When** the plan runs, **Then** it adds exactly one app space,
   private and covered by the clean-up rule, and changes nothing else.
2. **Given** the applied change, **When** the publishing and fetching credentials are used on the new
   space, **Then** they work as in User Stories 1 and 2 without any change to their rights.
3. **Given** an app name that breaks the naming rule, **When** the plan runs, **Then** it fails.
4. **Given** a removed entry, **When** the plan runs on a pull request, **Then** removing the space and
   its versions is blocked unless the pull request carries the `allow-destroy` label.

---

### User Story 7 - The owner is warned before storage costs money (Priority: P2)

The owner gets a warning, by the existing production alarm route, before total object storage leaves the
free allowance.

**Why this priority**: Images are large; a few dozen releases can outgrow a small allowance quietly.

**Independent Test**: Read the warning's threshold and route back, and trigger it once in a reviewed
test (lower threshold or test data), then restore it.

**Acceptance Scenarios**:

1. **Given** normal use, **When** the registry's storage, added to the other object storage counted
   against the same allowance, crosses the warning threshold, **Then** the owner is warned with a
   severity and a runbook entry.
2. **Given** the warning, **When** storage falls below the threshold, **Then** it clears on its own.

---

### User Story 8 - Both credentials can be rotated from written steps (Priority: P2)

The owner replaces either credential yearly, or at once after a suspected leak, by following the
runbook.

**Why this priority**: Rotation is rare but must work on the day it is needed.

**Independent Test**: Rotate each credential once, from start to finish, using only the runbook.

**Acceptance Scenarios**:

1. **Given** a routine rotation of either credential, **When** the steps are followed, **Then** the old
   one keeps working until the new one is in place and proved, so no release and no server rebuild
   fails in between.
2. **Given** a rotation after a suspected leak, **When** the steps are followed, **Then** the old
   credential is withdrawn in the same step that creates the new one, and the steps say what stops
   working until fabrica or pons has the new one.
3. **Given** a finished rotation, **When** the old credential is used, **Then** it is refused.
4. **Given** a rotation, **When** it is done, **Then** no code changed and the fetching secret kept its
   name and id.

### Edge Cases

- **A server is rebuilt months after its version was published**: the version must still be there; this
  is the case User Story 5 exists for.
- **Many releases in a short time**: e.g. staging is redeployed twenty times in a day while production
  stays on an old version. Production's version and its rollback targets must survive however many newer
  versions appear. The deploy labels guarantee it; the newest 5 alone would not.
- **A deploy label is not moved after a deploy**: the version actually running may lose its protection
  once 5 newer versions exist. The fabrica and pons contracts require the label to move before or with
  each deploy; the runbook says how to check that every running fingerprint carries a deploy label.
- **A version is removed by mistake**: there is no recycle bin for images. The runbook says how to
  restore service: rebuild the same release from fabrica, or roll the server forward to a kept version.
- **The registry is unreachable**: running containers keep running; only new fetches fail. The runbook
  covers it. Watching the registry's own health is not in scope.
- **The publishing credential leaks**: whoever holds it can publish new versions to existing app spaces
  but cannot overwrite one or delete one, and servers only run the exact fingerprint pons gives them. The
  runbook says how to find versions not published by fabrica.
- **The fetching credential leaks**: whoever holds it can download app images (and so read app code),
  but not change them. Rotation is the remedy.
- **A credential expires or is revoked by the provider**: releases or server rebuilds fail; the runbook
  entry for rotation applies. If the provider can warn ahead of expiry, the plan says so.
- **Third-party images** (databases, proxies): they come from their own publishers and are not stored
  here.
- **An app space removed in code while versions are in use**: blocked by the `allow-destroy` guard; the
  runbook says to move servers off it first.
- **An image part shared between versions**: removing one version must not break another that shares
  parts with it; this is the provider's job and the proof checks it once.

## Requirements *(mandatory)*

### Functional Requirements

**App spaces**

- **FR-001**: There MUST be one private app space per app, all in the production part of the account,
  under a common prefix that marks them as fabrica's.
- **FR-002**: The app spaces MUST be defined by one list in code; adding an app MUST be one entry in that
  list. App names MUST be validated against a naming rule.
- **FR-003**: The first and only app space in this change MUST be one for pons's test image.
- **FR-004**: No app space MAY be public, and anonymous listing and fetching MUST be refused.
- **FR-005**: A published release label MUST NOT be overwritten with different content, if the provider
  allows it. The four deploy labels are the only labels that may move. If the provider cannot protect
  release labels while letting deploy labels move, the plan MUST say so and FR-009's fingerprint rule
  carries the protection alone.
- **FR-006**: Removing an app space MUST be blocked by the existing `allow-destroy` guard.

**Credentials**

- **FR-007**: The publishing credential MUST belong to a dedicated identity that may only add versions to
  the app spaces listed in code and move deploy labels in them (reading them only as far as publishing
  requires). It MUST NOT delete
  versions, create app spaces, change any setting, fetch from outside the app spaces, or reach anything
  else in the account.
- **FR-008**: The fetching credential MUST belong to a second dedicated identity that may only list and
  fetch versions from the app spaces. It MUST NOT publish, relabel or delete, change any setting, or reach
  anything else in the account.
- **FR-009**: The contract with pons MUST state that servers run versions by fingerprint, never by a
  label alone.
- **FR-010**: Each identity MUST hold only the one credential type the registry needs. The rule that no
  identity terra manages holds that credential type MUST be relaxed for these two identities only, and
  stay in force for every other identity.

**Clean-up**

- **FR-011**: Old versions MUST be removed automatically, but the following MUST never be removed,
  whatever their age or last fetch: (a) every version carrying one of the deploy labels `prod`,
  `prod-previous`, `staging` or `staging-previous`; (b) the newest 5 versions of each app. Moving the
  deploy labels is the release process's job (fabrica), not terra's.
- **FR-012**: Leftover unlabelled image parts MUST be removed automatically after a period set in the
  plan.
- **FR-013**: The clean-up MUST NOT need a third standing credential with delete rights outside the
  provider's own mechanism; if the provider's mechanism cannot express FR-011, the plan MUST say so and
  propose the narrowest alternative before any build.
- **FR-014**: Automated checks that need no cloud access MUST fail if the rule keeps less than FR-011
  requires, or is removed.

**Delivery and handover**

- **FR-015**: The fetching credential MUST be delivered only as a secret in the production vault, named
  with the `pons-` prefix, carrying the registry address, user name and credential, readable only by
  pons's production identity. pons's test and development identity and every server identity MUST be
  refused.
- **FR-016**: The publishing credential MUST be readable only by the owner, who copies it into fabrica's
  release environment. No pons or server identity MAY read it.
- **FR-017**: No credential MAY appear in code, variable files, plans, logs or outputs. Outputs MAY give a
  secret's id, the registry address and the app space names. Credentials may be present in private state,
  as other generated credentials are.
- **FR-018**: Only production servers fetch. uat and dev MUST get no fetching credential and no right to
  read the fetching secret. A uat run of pons stops at the point of logging in.

**Warnings and instructions**

- **FR-019**: The owner MUST be warned, by the existing production alarm route, before the account's total
  object storage counted against the free allowance (registry, media stores and state stores together)
  leaves it. The threshold MUST leave room for at least one more release of every app. If the provider
  exposes no figure for the registry's storage, the plan MUST say so and give the nearest check.
- **FR-020**: Every alarm in this feature MUST carry a severity and a `docs/runbook.md` entry.
- **FR-021**: `docs/runbook.md` MUST cover: rotating each credential (routine and after a leak), storage
  growth, recovering from a removed version, an unreachable registry, and adding or removing an app.
- **FR-022**: A pons contract page and the list of vault secrets MUST describe the fetching secret, its
  fields, its reader, the fingerprint rule (FR-009), the deploy labels it relies on, and what pons must
  do after a rotation. fabrica's side (where the publishing credential goes, release labels never
  reused, and moving the deploy labels with every deploy and rollback) MUST be written down for fabrica.

**Proof and cost**

- **FR-023**: Automated checks that need no cloud access MUST fail if either identity gains a right
  beyond FR-007 or FR-008 or another credential type, if an app space becomes public, if a credential
  reaches an output, or if pons's test and development identity gains the fetching secret.
- **FR-024**: A dated proof record MUST show the result of every acceptance scenario in User Stories 1 to
  5, one rotation of each credential, and the clean-up keeping a version in use. No credential value may
  be printed.
- **FR-025**: The expected monthly cost MUST be 0 USD and MUST be stated in each pull request.

### Key Entities

- **App list**: the one list in code naming every app; each entry yields one app space.
- **App space**: private; holds the versions of one app; covered by the clean-up rule.
- **Version**: release label plus fingerprint; never overwritten once published. May also carry deploy
  labels.
- **Clean-up rule**: what is removed and when, and what is always kept (FR-011).
- **Publishing identity and credential**: add versions only; read by the owner only.
- **Fetching identity and credential**: fetch only; delivered to pons through the production vault.
- **Storage warning**: the alarm on total free-allowance storage.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The publishing credential publishes a test version in 1 of 1 attempts, and 100% of the
  forbidden actions tried with it (delete, overwrite, new app space, settings, outside the registry) are
  refused.
- **SC-002**: The fetching credential fetches the test version on a production server in 1 of 1
  attempts, and 100% of the publish, relabel and delete attempts with it are refused.
- **SC-003**: 100% of anonymous list and fetch attempts are refused.
- **SC-004**: After the clean-up runs on a space holding more versions than the rule keeps, 100% of the
  versions with a deploy label and 100% of the newest 5 remain, including a labelled version older than
  every other limit, and every other version past the removal period is gone.
- **SC-005**: Of all pons and server identities, exactly 1 can read the fetching credential (pons's
  production identity) and 0 can read the publishing credential.
- **SC-006**: Each credential appears 0 times in the repository, plans, logs and outputs.
- **SC-007**: Adding an app changes 1 line of the app list and adds exactly 1 resource group in the plan.
- **SC-008**: Each credential is rotated once from the runbook alone, in under 30 minutes, with no code
  change and no failed release or fetch during a routine rotation.
- **SC-009**: The owner is warned before total storage reaches 100% of the free allowance.
- **SC-010**: The monthly cost is 0 USD.

## Assumptions

- **Provider**: Oracle's own container registry, as the brief proposes: no new supplier, private by
  default, reached from the servers through the existing service gateway, and portable because images
  follow the open standard (constitution IX). GitHub's free plan is too small (pons's guide: 500 MB
  stored, 1 GB transfer a month).
- **Cost**: see Scope & Impact. Unconfirmed: whether registry storage counts against the 20 GiB object
  storage allowance, the free allowance if any, and whether same-region fetches are free. The plan
  confirms them; if registry storage cannot be free, the spec returns to the owner before building.
- **Credential type**: the registry accepts a user name plus a token, which bootstrap can create; the
  provider allows two tokens per identity, which makes overlap during routine rotation possible. The
  plan confirms.
- **Publishing also reads**: standard publishing tools check what is already stored before uploading, so
  the publishing identity may need to read inside the app spaces. That is accepted; it gains no fetch
  outside them and no delete.
- **Where the publishing credential lives**: in a place only the owner reads (for example the production
  vault under a name no pons or server identity can read). fabrica's release environment is in fabrica's
  repository and is set by the owner, outside terra.
- **Deploy labels**: Oracle's clean-up can exempt named labels, so (a) of FR-011 is expected to need no
  extra credential; counting the newest 5 may not be expressible there, which FR-013 covers.
- **uat**: pons tests on uat without fetching app images; an end-to-end fetch test happens on production
  with pons's test image only.
- Staging runs on the production servers, so it uses the same fetching credential; it needs no app space
  of its own because a version is promoted, not rebuilt.
- Owner steps: the bootstrap and prod applies, copying the publishing credential into fabrica, the proofs
  and the first rotations.

## Dependencies

- The production vault and pons's split identities (specs 001 and 011).
- The production alarm route (spec 004) and the media storage alarm (spec 007), whose allowance the
  registry is assumed to share.
- The production servers' service gateway (spec 003).
- Linked pons work (brief 7): logging servers in with the fetching secret and running versions by
  fingerprint. Linked fabrica work (build step 3): the release job, release labels, and moving the
  deploy labels with every deploy and rollback.

## Out of Scope

- Building images (fabrica) and running them (pons).
- Third-party images, which come from their own publishers; a mirror or cache of them.
- Scanning images for vulnerabilities and signing them.
- Watching the registry's own availability.
- Registries or fetching credentials for uat or dev.
