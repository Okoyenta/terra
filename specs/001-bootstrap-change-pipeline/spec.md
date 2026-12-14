# Feature Specification: Bootstrap and the Change Pipeline

**Feature Branch**: `001-bootstrap-change-pipeline`

**Created**: 2026-12-06

**Status**: Draft

**Input**: User description: "Set up the foundation of the terra infrastructure repository so that every change to our cloud account goes through a pull request, a posted plan and the owner's explicit approval, and a leaked everyday credential can never take over the account. The repository must check every commit for formatting, validity, lint, security problems and up-to-date module docs. It must also run automated tests that work only against plans and mocks, never real resources. Bootstrap creates the parent compartment and three private, versioned state stores: one for normal stacks, one for bootstrap itself, and one for the throwaway uat environment. Each can be read only by the credential that needs it and by the owner. Bootstrap is the only place that creates users, groups, permissions and keys. That covers: an everyday CI identity with no rights over identity; a separate identity CI identity, used only for bootstrap; a uat-only identity confined to the uat compartment; a dev operator that can only start and stop the dev server; separate prod and staging media-storage users; per-environment rules letting servers read only their own environment's secrets; the configuration tool's read access to the specific secrets it needs; a separate token-creating Cloudflare credential, used only by bootstrap, that issues per-bucket backup keys and a site-deploy token. Applies run in CI only after the owner approves, with separate approval environments per credential. The very first bootstrap run happens from the owner's laptop, and its state then moves into its own store. Done means proving that a concurrent plan waits for the lock, that the stores are private and versioned, and that no credential can act beyond its scope. Keys rotate yearly and immediately on suspected exposure. The cost is zero."

## Clarifications

### Session 2026-12-06

- Q: Should bootstrap also issue the everyday and uat Cloudflare tokens? → A: Bootstrap issues the
  everyday token. No uat Cloudflare token is issued in this feature: Cloudflare cannot confine a
  token to uat's tunnels, Access apps and records, so the uat Cloudflare credential is decided in
  the uat brief (brief 5).
- Q: Where do the environment compartments and secret vaults come from? → A: Bootstrap creates
  `ai/prod`, `ai/uat`, `ai/dev` and one secret vault per environment, so every identity rule names
  something that exists. The global stack no longer creates compartments.
- Q: How do bootstrap-issued keys reach their consumers? → A: Keys pons uses (media-storage keys,
  R2 backup keys) are written into the consuming environment's vault and only the secret id is
  output. The site-deploy token, used by fabrica's CI which has no cloud identity, is a sensitive
  output the owner copies into fabrica's CI secrets, following the README.
- Q: Approve the three spec deltas found in planning (plan.md D1–D3)? → A: Approved by the owner.
  D1: two read-only plan identities and `*-plan` environments (FR-011, FR-012, FR-025). D2: pons
  may also read instances and VNICs in the environment compartments (FR-017). D3: bucket-to-bucket
  denial for the media-storage and R2 keys is proven in briefs 7 and 8 (US4 scenario 5, FR-028).
- Q: GitHub's free plan has no required reviewers or branch protection on private repositories;
  how are applies approved? (2026-12-07) → A: The owner starts `apply` by hand on `main` and types
  the counts of the plan reviewed on the pull request; the apply refuses unless its fresh plan
  matches. Recorded as a constitution Active Exception (VI) until reviewers are available.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `bootstrap` (new). No other stack exists yet; `global`, `prod`, `uat` and `dev` later consume what this creates. |
| Resources added | Parent `ai` compartment and the `ai/prod`, `ai/uat`, `ai/dev` compartments; one secret vault per environment; three private, versioned state stores (stacks, bootstrap, uat); users, groups and permission rules for every credential listed in FR-010 to FR-019; the identities' keys; Cloudflare tokens issued by the bootstrap-only token creator; repository checks, automated tests and the CI plan/apply pipeline with its approval environments. |
| Resources changed | None (greenfield). |
| Monthly cost | 0 USD. Identities, permission rules, compartments and Cloudflare tokens are free; virtual vaults with software-protected keys and their few secrets are within the Always Free allowance; the three state stores hold a few MB within the Always Free object-storage allowance; CI runs within the free allowance for the repository. |
| uat test required | No. Nothing here is server-level, and the uat stack does not exist yet. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Every commit and pull request is checked automatically (Priority: P1)

The owner (the only engineer) commits a change to the repository. Before the commit lands, and
again on the pull request, the repository checks formatting, validity, lint rules, security
problems and whether every module's generated docs are up to date, and runs the automated test
suite. The tests use only plans and mocked providers, so they need no cloud credentials and
cannot create, change or read any real resource.

**Why this priority**: It needs no cloud account and protects every later change, including the
bootstrap code itself. It is the smallest slice that delivers value on its own.

**Independent Test**: In a clean checkout with no cloud credentials, introduce one deliberate
defect of each kind (bad formatting, invalid configuration, lint violation, a security finding,
stale module docs, a failing test) and confirm each one is caught locally and on the pull request,
and that a clean change passes.

**Acceptance Scenarios**:

1. **Given** a change with a formatting error, **When** the owner commits it, **Then** the local
   check fails and names the file, and the same check fails on the pull request.
2. **Given** a module whose inputs changed but whose docs were not regenerated, **When** checks
   run, **Then** they fail and say the docs are stale.
3. **Given** a change that introduces a new high or critical security finding, **When** checks
   run, **Then** they fail.
4. **Given** a runner with no cloud credentials at all, **When** the test suite runs, **Then**
   every test runs to completion and passes or fails on its own merits, with no attempt to
   contact a cloud API.

---

### User Story 2 - Bootstrap lays a safe foundation, then hands itself to CI (Priority: P2)

The owner, after choosing the home region and creating the accounts by hand, runs bootstrap once
from their laptop. It creates the parent compartment, the environment compartments, one secret
vault per environment, the three state stores and every identity with its permissions. The owner then moves bootstrap's own state from the laptop into the
bootstrap state store and deletes the local copy. From then on bootstrap changes go through the
same pull-request, plan and approval flow as everything else, using the identity CI credential.

**Why this priority**: Every later stack needs the state stores and the credentials. Nothing in
the cloud can be changed through CI until this exists.

**Independent Test**: After the first run and state move, open a pull request that changes a
harmless bootstrap value (for example a description) and confirm a plan is posted that shows only
that change, and that the apply waits for the owner's approval in the identity environment.

**Acceptance Scenarios**:

1. **Given** an empty tenancy in the chosen home region, **When** the owner runs bootstrap from
   their laptop and confirms, **Then** the parent and environment compartments, the three vaults, the
   three state stores, identities and permission rules exist and nothing else was created.
2. **Given** bootstrap's state on the laptop, **When** the owner moves it into the bootstrap state
   store, **Then** a subsequent plan from CI shows no changes, and no state file remains on the
   laptop.
3. **Given** the state has moved, **When** a pull request changes bootstrap, **Then** CI posts the
   plan on the pull request and the apply runs only after the owner approves it.

---

### User Story 3 - Every change flows PR → posted plan → owner approval → apply (Priority: P2)

For any stack, opening or updating a pull request posts a plan for each affected stack. Merging
does not change anything by itself: the apply job waits until the owner approves it in the
approval environment that holds the credential for that stack. Bootstrap, everyday stacks and uat
each use a separate approval environment holding only their own credential.

**Why this priority**: This is the core promise of the feature: no change to the account happens
without a reviewed plan and an explicit approval.

**Independent Test**: Open a pull request touching a stack and confirm the plan comment appears;
merge it and confirm the apply is held until approval; reject the approval and confirm nothing
changed.

**Acceptance Scenarios**:

1. **Given** a pull request touching a stack, **When** it is opened or updated, **Then** a plan
   for that stack is posted on the pull request within the CI run, with secrets masked.
2. **Given** a merged change to `global`, `prod`, `dev` or `bootstrap`, **When** the apply job
   starts, **Then** it waits for the owner's approval and applies exactly the reviewed change.
3. **Given** an apply job for an everyday stack, **When** it runs, **Then** it can use only the
   everyday credential, never the identity or uat credential.
4. **Given** two plans of the same stack started at the same time, **When** both run, **Then** the
   second waits for the first's lock (or fails with a lock message) rather than running
   concurrently.

---

### User Story 4 - A leaked credential opens as little as possible (Priority: P3)

Each credential can do only its own job. If the everyday CI key leaked, the holder could not
create users, change permissions, issue keys, or read the bootstrap or uat state. If the uat key
leaked, the holder could act only inside the uat compartment and uat's state store. If a media
storage key leaked, only its own bucket would be reachable.

**Why this priority**: It is the security outcome the whole design exists for, but it is proven
after the identities exist (Story 2).

**Independent Test**: Run the scope-proof procedure: for each credential, attempt one action just
outside its scope and confirm it is denied, and one action inside its scope and confirm it is
allowed. Record the results.

**Acceptance Scenarios**:

1. **Given** the everyday CI credential, **When** it tries to create a user or change a permission
   rule, **Then** the request is denied.
2. **Given** the everyday CI credential, **When** it tries to read the bootstrap or uat state
   store, **Then** the request is denied.
3. **Given** the uat credential, **When** it tries to read the stacks state store or change
   anything outside the uat compartment, **Then** the request is denied.
4. **Given** the dev operator credential, **When** it tries anything other than starting or
   stopping the dev server, **Then** the request is denied.
5. **Given** the prod media-storage key, **When** it tries to read the staging media bucket,
   **Then** the request is denied, and vice versa. *(Proven in briefs 7 and 8, when the buckets
   exist; here those keys are proven unable to reach any state store.)*
6. **Given** anyone without credentials, **When** they try to list or read any state store,
   **Then** the request is denied.

---

### User Story 5 - Keys are rotated on schedule and on suspicion (Priority: P4)

Once a year, and immediately when a key may have been exposed, the owner rotates it by following
the README. Rotation needs no code change beyond what the documented procedure states, causes no
outage for the consumer, and leaves the old key revoked.

**Why this priority**: Rotation matters only after keys exist and is a periodic task.

**Independent Test**: Rotate one key of each kind (an API signing key, a storage access key, a
Cloudflare token) following the README, confirm the consumer works with the new key and that the
old key is rejected.

**Acceptance Scenarios**:

1. **Given** a key reported as exposed, **When** the owner follows the README, **Then** a new key
   is in place and the old one is revoked before any other remediation work starts.
2. **Given** a key that is 12 months old, **When** the yearly rotation reminder fires, **Then** the
   owner rotates it with the documented procedure.

---

### Edge Cases

- **Laptop lost or wiped after the first run but before the state move**: the README states that
  the move happens in the same session as the first run; if state is lost, recovery is by
  adopting the existing resources with import blocks, never by hand edits.
- **The state move is interrupted**: the local copy is kept until a CI plan shows zero changes
  against the moved state; only then is it deleted.
- **A plan holds the lock and the run dies**: the lock is released by the owner through the
  documented procedure only after confirming no run is active; `-lock=false` is never used.
- **An object in a state store is deleted or overwritten**: versioning keeps the previous version
  and the README documents restoring it.
- **A per-user key limit is reached** (the cloud allows only a few keys per user): rotation adds
  the new key before deleting the old, and the procedure checks the limit first.
- **An identity rule names a compartment, vault, bucket or secret that does not exist yet**: the
  rule must still be valid and take effect when the target is created (see FR-019).
- **Someone changes an identity or permission in a console by hand**: the next bootstrap plan
  shows the difference and it is reverted through a pull request.
- **A pull request comes from a fork or an unmerged branch**: it gets checks and, at most, a plan
  with read-only rights; it can never reach an approval environment's credential.
- **The uat stack needs Cloudflare access before brief 5 decides how to confine it**: no uat
  Cloudflare token exists, so uat cannot create tunnels or records until that decision is made;
  the everyday token is never placed in the uat approval environment as a shortcut.
- **A vault is removed by mistake**: vault deletion has a waiting period of at least 7 days during
  which it can be cancelled; the README documents cancelling it.
- **The token-creating Cloudflare credential leaks**: it is the most powerful Cloudflare key, so it
  lives only in the identity approval environment, and the README treats it as a priority-one
  rotation.

## Requirements *(mandatory)*

### Functional Requirements

**Repository checks and tests**

- **FR-001**: The repository MUST check every commit locally and every pull request in CI for
  formatting, configuration validity, lint rules, security findings and up-to-date generated
  module docs, and MUST fail on any failure.
- **FR-002**: The security check MUST fail on any new high or critical finding; accepted findings
  MUST be listed with a reason in a committed file.
- **FR-003**: The repository MUST include an automated test suite that runs only against plans and
  mocked providers, with no cloud credentials available to it, and MUST run on every pull
  request.
- **FR-004**: The tool versions used by the checks MUST be pinned so local and CI results match.

**State stores and the parent compartment**

- **FR-005**: Bootstrap MUST create the parent `ai` compartment and the environment compartments
  `ai/prod`, `ai/uat` and `ai/dev` beneath it.
- **FR-005a**: Bootstrap MUST create one secret vault per environment (prod, uat, dev), each in
  its own environment's compartment, so other stacks find them by name without reading each
  other's state.
- **FR-006**: Bootstrap MUST create three state stores: one for normal stacks (`global`, `prod`,
  `dev`), one for bootstrap only, and one for uat only. Each MUST be private (no public access),
  versioned, and MUST support locking so two runs on the same state cannot proceed at once.
- **FR-007**: Each state store MUST be readable and writable only by the owner and the one
  credential that needs it: the stacks store by the everyday CI credential, the bootstrap store
  by the identity CI credential, the uat store by the uat credential.
- **FR-008**: The first bootstrap run MUST happen from the owner's laptop. Its state MUST then be
  moved into the bootstrap state store, verified by a CI plan with zero changes, and the local
  copy deleted. Every later bootstrap change MUST go through CI with approval.
- **FR-009**: The README MUST document the manual prerequisites the spec does not automate:
  creating the cloud and Cloudflare accounts, the Pay As You Go upgrade, choosing the home region,
  and creating the owner's own access and the first bootstrap-only credentials.

**Identities and permissions (bootstrap only)**

- **FR-010**: Bootstrap MUST be the only place in the repository that creates users, groups,
  permission rules and keys. No other stack's credential MAY have rights to do so.
- **FR-011**: An **everyday CI identity** MUST be able to manage resources in the `ai/prod` and
  `ai/dev` compartments and the tenancy budget, and read/write the stacks state store; it MUST NOT
  have any rights over identity (users, groups, permission rules, keys), MUST NOT act in `ai/uat`
  except to use the uat vault and its key, and manage secrets and the alert topic there (amended
  by spec 005: global writes the permanent uat tunnel and Access tokens and the `uat-alerts` topic;
  no network, instance or other right in `ai/uat`), and MUST NOT read the bootstrap or uat state
  store. A separate **everyday plan identity** MUST
  have the same scope read-only, plus writing lock objects only in the stacks state store, so pull
  requests can be planned without a credential that can change anything.
- **FR-012**: A separate **identity CI identity**, used only by bootstrap in CI, MUST have the
  rights bootstrap needs (identity management and the bootstrap state store) and nothing used by
  everyday stacks. A separate **identity plan identity** MUST have the same scope read-only, plus
  writing lock objects only in the bootstrap state store.
- **FR-013**: A **uat identity** MUST be confined to the uat compartment and the uat state store,
  with no read access to any other compartment's resources or to any other state store.
- **FR-014**: A **dev operator identity** MUST be able only to start and stop the dev server and
  see its state, and (amended by spec 010 research R3) to manage dev alarms and read dev metrics so
  it can set and clear the suppression on dev's down alarm; it MUST NOT move alarms out of `ai:dev`
  or act outside `ai:dev`. (Excluding alarm create and delete made OCI refuse the suppression,
  2026-12-11.)
- **FR-015**: Two **media-storage identities**, one for prod and one for staging, MUST each reach
  only its own media bucket (`ai-media-prod` or `ai-media-staging`), each with its own access key.
- **FR-016**: **Per-environment server rules** MUST let the servers of prod, uat and dev read only
  the secrets of their own environment, never another environment's.
- **FR-017**: The **configuration tool (pons)** MUST get its own identity with read access to only
  the specific named secrets it needs, plus the read-only inventory access its tag-based server
  discovery needs (instances and VNICs in `ai/prod`, `ai/uat`, `ai/dev`, and listing
  compartments), and no other rights. (Amended by spec 011: two identities. `pons` has these rights in
  `ai/prod` only; `pons-uat-dev` has the inventory of `ai/uat` and `ai/dev` and one named secret in
  each, `pons-access-ci`.)
- **FR-018**: A **token-creating Cloudflare credential**, used only by bootstrap and held only in
  the identity approval environment, MUST issue: one backup key per R2 backup bucket (each limited
  to its bucket); one site-deploy token limited to the Pages projects; and the **everyday
  Cloudflare token** used by `global`, `prod` and `dev`, limited to the zones and products those
  stacks manage. This feature MUST NOT issue a uat Cloudflare token; the uat Cloudflare
  credential is decided in the uat brief, because Cloudflare cannot confine a token to uat's own
  tunnels, Access apps and records.
- **FR-019**: Every identity rule that names an environment compartment or vault MUST refer to
  one created by bootstrap itself (FR-005, FR-005a), so a single bootstrap run creates every rule
  and the scope proof (FR-028) covers uat and dev from the first run.
- **FR-020**: Keys that bootstrap issues for other consumers MUST reach their consumer without
  appearing in code, logs or plan comments:
  - media-storage keys (prod and staging) and R2 backup keys MUST be written into the prod vault
    as secrets, and bootstrap MUST output only their secret ids; pons reads them with its own
    identity (FR-017);
  - the site-deploy token MUST be a sensitive output that the owner copies into fabrica's CI
    secrets, following the README procedure, at creation and at every rotation.
- **FR-021**: API signing keys for CI identities MUST be generated outside the repository; only
  the public half is registered by bootstrap, so private keys never enter state.
- **FR-022**: Every permission rule MUST name its exact scope; no rule MAY grant "manage all
  resources in tenancy" to any credential other than the owner's own.

**Pipeline and approvals**

- **FR-023**: Every pull request MUST get a posted plan for each affected stack, with secrets
  masked.
- **FR-024**: Applies to `bootstrap`, `global`, `prod` and `dev` MUST run only in CI, only from the
  main branch, and only after the owner approves. While the repository cannot use required
  reviewers (constitution VI, Active Exception), the approval is the owner starting the apply by
  hand with the counts of the plan they reviewed; the apply MUST refuse when its plan differs.
- **FR-025**: There MUST be separate approval environments per credential: identity apply and
  identity plan (bootstrap only), everyday apply and everyday plan (global, prod, dev), uat and dev
  operator. Each holds only its own credential. Plan environments hold read-only credentials and
  may be used by pull-request branches; apply environments accept `main` only. The uat
  environment requires no approval click, because triggering the uat workflow is the approval
  (constitution VI); it still holds only the uat credential.
- **FR-026**: Pull requests from forks or unmerged branches MUST NOT reach any approval
  environment's credential.
- **FR-027**: No pipeline step MAY use `-lock=false` or `-target`, and none MAY auto-approve a prod
  apply outside the approved job.

**Proof and rotation**

- **FR-028**: Before the first real apply of any other stack, the owner MUST record proof that:
  (a) a second concurrent plan on the same state waits for or is refused by the lock; (b) each
  state store denies anonymous access and keeps previous versions; (c) each credential is denied
  one action just outside its scope and allowed one inside it (User Story 4). Bucket-to-bucket
  denial for the media-storage and R2 keys is proven in briefs 7 and 8, when those buckets exist.
- **FR-029**: The README MUST document rotating each kind of key: yearly, and immediately on
  suspected exposure, rotation first before anything else. Rotation MUST need no code change
  other than what the procedure states.
- **FR-030**: Each key MUST carry or be recorded with its creation date so the yearly rotation can
  be tracked.

### Key Entities

- **State store**: a private, versioned, lockable place where one group of stacks keeps its
  state. Three exist: stacks, bootstrap, uat. Attributes: who may read/write it, versioning on.
- **Identity**: a non-human user or group with one job (everyday CI, identity CI, uat CI, dev
  operator, media storage prod, media storage staging, pons production, pons uat and dev). Attributes: its permission rules,
  its keys, the approval environment or consumer that holds its key.
- **Permission rule**: a statement granting one identity one set of rights on one scope
  (compartment, store, bucket, secret, instance).
- **Key / token**: a credential belonging to an identity, with a creation date, a consumer and a
  rotation procedure.
- **Secret vault**: one per environment, in that environment's compartment; holds that
  environment's secrets. Only that environment's servers, pons (for named secrets) and bootstrap
  (which writes the keys it issues) may reach it.
- **Approval environment**: a CI environment holding exactly one credential, with or without a
  required owner approval.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of changes to the cloud account after the first bootstrap run arrive through a
  pull request with a posted plan and, except uat, an owner approval; zero changes are made from a
  laptop or a console.
- **SC-002**: Each of the six check kinds (format, validity, lint, security, docs, tests) catches
  its deliberately planted defect on the first try, locally and on the pull request.
- **SC-003**: The automated test suite completes on a runner with no cloud credentials, with zero
  calls to a cloud API.
- **SC-004**: In the scope proof, 100% of out-of-scope attempts are denied for every credential,
  and 100% of in-scope attempts succeed.
- **SC-005**: A second concurrent plan on the same state never runs at the same time as the first.
- **SC-006**: All three state stores deny anonymous access and retain previous versions of every
  overwritten object.
- **SC-007**: A key can be rotated end to end by following the README in under 30 minutes, with
  no outage for its consumer.
- **SC-008**: The feature adds 0 USD to the monthly bill.

## Assumptions

- The owner has already created the cloud tenancy (upgraded to Pay As You Go, in the chosen home
  region) and the Cloudflare account, and holds their own administrator access; these are manual
  prerequisites, out of scope.
- The token-creating Cloudflare credential and the identity CI credential's first key are created
  by hand once, because nothing can create the first credential that creates the others; this is
  documented in the README.
- The R2 backup buckets and Pages projects are created later by the global stack (brief 8);
  bootstrap scopes keys to their fixed names in advance.
- The tenancy budget itself, the drift check and all other stacks are out of scope (brief 2
  onwards). The environment compartments move from brief 2 into this feature.
- The uat Cloudflare credential is out of scope and decided in brief 5 (FR-018).
- Pages may later deploy through its own repository connection, which would make the site-deploy
  token unnecessary; that is evaluated in brief 8, not here.
- The Better Stack API token and the GitHub repository settings are outside the cloud account and
  are set up by hand, documented in the README.
- Scope proofs (FR-028) are a one-time manual procedure with recorded results, not part of the
  automated test suite, which never touches real resources.
- Moving the bootstrap state into its store uses the tool's standard backend migration, not a
  state-editing command, so it complies with constitution I.
- Where the brief asks for an owner approval on uat applies, the constitution takes precedence:
  uat runs without an approval click but with its own confined credential.
