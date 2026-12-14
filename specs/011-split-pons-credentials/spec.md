# Feature Specification: Separate pons credentials for production and for test and development

**Feature Branch**: `011-split-pons-credentials`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Split the credentials we give our server-configuration repository, pons,
so that code from an unmerged branch can never reach production. Today it has one cloud identity that
can read every production secret meant for it, plus the access tokens for the throwaway test and
development environments, and one login key accepted on servers in all three. After this change, the
existing identity and login key work for production only, and a second identity and login key work for
the test and development environments only. The second identity can list the servers of those two
environments and read only the access token for each. It cannot read any production secret, list
production servers, or log in to them. The private halves of the keys never enter this repository.
Done means: a proof run shows each identity reading what it should and being refused everything else;
a new test server accepts only the owner's key and the new key; production accepts no new key; and the
rotation instructions cover both sets. No server is replaced and nothing else changes for production.
The cost is zero."

## Clarifications

### Session 2026-12-14

- Q: uat and dev share a set, so branch code on uat could reach a running dev server, and git credentials
  kept there could push to `main` and so reach production. How is that route closed? → A: the set stays
  shared, and dev never holds a git credential that can push (FR-015).

## Terms

- **Production set**: the existing cloud identity (`pons`) and the existing login key (`pons-ci`).
- **Test and development set**: the second cloud identity and the second login key this feature adds.
- **Access token**: the credential that lets pons through the login gate in front of an environment's
  servers. Each environment has its own, stored in its own vault as `pons-access-ci`.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `bootstrap` (the second identity; the existing one narrowed to prod). `uat` and `dev` (the login keys given to a new server). `prod` and `global` are not changed. |
| Resources added | 1 cloud identity for pons with its group, read-only rules and registered public key. |
| Resources changed | The existing pons identity's rules lose `ai/uat` and `ai/dev`. The public keys that uat and dev give a new server: the new key replaces `pons-ci`; the owner's key stays. |
| Servers replaced | None. Login keys are applied only when a server is first created, so the running dev server is not touched by this change. |
| Monthly cost | **0 USD.** Identities, rules and keys are free, and the uat test run is within the free allowance. |
| uat test required | **Yes.** The keys a uat server is created with change, so the pull request needs a uat run from its branch (constitution VI). That run is also the proof for User Story 3. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Unmerged code cannot reach production (Priority: P1)

The owner lets pons run code from an unmerged branch against the throwaway test server, using the test
and development set. Whatever that code does with its credentials, it cannot read a production secret,
find a production server or log in to one.

**Why this priority**: This is the reason for the feature. Today the same run would hold the database
admin password and a key accepted on every production server.

**Independent Test**: With only the test and development set, try each production secret pons uses,
the production server list and a login to each production server. Every attempt is refused.

**Acceptance Scenarios**:

1. **Given** the second identity, **When** it reads any secret in the production vault, **Then** it is
   refused. This includes the staging media and backup keys, which are kept in that vault.
2. **Given** the second identity, **When** it lists servers in the production environment, **Then** it
   is refused.
3. **Given** the second login key, **When** it is offered to `app` or `workers`, **Then** the server
   refuses it, even for someone who has already passed the login gate.
4. **Given** the uat or dev access token, **When** it is presented at a production server's login gate,
   **Then** the gate refuses it.

---

### User Story 2 - pons can work on test and development with the new set (Priority: P1)

pons, using the test and development set, finds the uat and dev servers by their tags and reads each
environment's access token.

**Why this priority**: Without it, pons has no safe way to configure uat or dev, and the pressure would
be to use the production set there.

**Independent Test**: With the second identity, list the servers of each of the two environments and
read the access token of each; both succeed, and every other secret there is refused.

**Acceptance Scenarios**:

1. **Given** a uat server exists, **When** the second identity lists servers in uat and in dev, **Then**
   it sees each server with its tags and private address.
2. **Given** the second identity, **When** it reads `pons-access-ci` in the uat vault and in the dev
   vault, **Then** both reads succeed.
3. **Given** the second identity, **When** it reads any other secret in those vaults, such as a server's
   tunnel token, **Then** it is refused.
4. **Given** the second identity, **When** it tries to start, stop, change or delete a server, or to
   read a Terraform state store, **Then** it is refused.

---

### User Story 3 - A new test server accepts only the right keys (Priority: P1)

The owner creates a uat server. It accepts the owner's key and the new key, and refuses the production
key.

**Why this priority**: It completes the split in the other direction and proves the new key works
before pons depends on it.

**Independent Test**: Create uat from the pull request's branch, inspect the accepted keys, and try a
login with each of the three keys.

**Acceptance Scenarios**:

1. **Given** a uat server created after this change, **When** the owner lists the login keys it
   accepts, **Then** there are exactly two: the owner's and the new one.
2. **Given** that server, **When** pons logs in with the uat access token and the new key, **Then** it
   gets a shell.
3. **Given** that server, **When** the production login key is offered, **Then** it is refused.
4. **Given** dev is ever rebuilt, **When** the new dev server starts, **Then** it also accepts exactly
   the owner's key and the new key.

---

### User Story 4 - Production is unchanged, and the production set works there only (Priority: P1)

pons keeps reading every production secret it reads today and logging in with the key it has today. The
production identity is refused in uat and dev, and the production login key is refused by every server
created there after this change. The running dev server follows once pons swaps its key (FR-013).

**Why this priority**: The split must not break production or widen anything there.

**Independent Test**: Before and after the change, read each production secret pons is granted and list
the production servers; results are identical. The same identity is then refused in uat and dev.

**Acceptance Scenarios**:

1. **Given** the change is applied, **When** the existing identity reads each production secret on its
   list and lists production servers, **Then** every read succeeds as before.
2. **Given** the change is applied, **When** the existing identity lists servers or reads the access
   token in uat or dev, **Then** it is refused.
3. **Given** the pull requests, **When** they are merged and applied, **Then** they changed no file
   production is built from, and the next drift check reports production clean.
4. **Given** `app` and `workers`, **When** their accepted login keys are compared before and after,
   **Then** they are the same.

---

### User Story 5 - Either set can be rotated without touching the other (Priority: P2)

The owner follows written steps to replace the cloud key or the login key of either set, yearly or at
once after a suspected exposure.

**Why this priority**: Rotation is rare, but must be ready on the day a key leaks. Today's
instructions do not cover login keys at all.

**Independent Test**: A reader follows the instructions for each of the four keys and can name, for
each, where the new key goes, how running servers get it, how to check the old one is refused, and that
the other set is untouched.

**Acceptance Scenarios**:

1. **Given** the rotation instructions, **When** the owner looks up either cloud key, **Then** they
   find its own steps and where its private half is held.
2. **Given** the rotation instructions, **When** the owner looks up either login key, **Then** they
   learn that changing it here affects only servers created afterwards, and how running servers are
   updated through pons.
3. **Given** a suspected exposure of the test and development set, **When** the owner rotates it,
   **Then** no production credential, server or run is involved.

### Edge Cases

- **The running dev server**: it was created with `pons-ci` and keeps accepting it until pons swaps the
  key in place. Until then the production login key still opens dev and the new key does not. This does
  not weaken production. It is linked pons work, recorded as open until done (FR-013).
- **dev is stopped**: the swap needs dev started first. The identity proof does not: a stopped server
  is still listed and its vault can still be read.
- **No uat server exists during the proof**: listing uat returns an empty list, which counts as
  allowed. Refusal must be an authorisation error, not an empty list.
- **A refusal that proves nothing**: the cloud gives the same error for "not allowed" and "does not
  exist". A refused read counts only if the target is known to exist (FR-010).
- **A uat server created before the change and still running**: it keeps the old keys; the reaper
  removes it within 3 hours.
- **A production server is replaced later**: it starts with the owner's key and `pons-ci`, as today.
- **A new production secret is added for pons**: only the production identity gains it; tests fail if
  the second identity is ever granted anything in production.
- **Both public keys are the same by mistake**: tests fail, because the split would exist in name only.
- **A uat run from a branch reaches dev**: possible while dev is running, because the two share a set.
  Accepted risk (see Assumptions); dev holds nothing that can push to `main` (FR-015).

## Requirements *(mandatory)*

### Functional Requirements

**Cloud identities**

- **FR-001**: The existing pons identity MUST keep exactly its production rights: the named production
  secrets it is granted today and the production server inventory.
- **FR-002**: The existing pons identity MUST lose every right in uat and dev.
- **FR-003**: A second pons identity MUST be able to list the servers of uat and dev, with the tags and
  private addresses pons's inventory needs, and to read the contents of one secret in each of those
  environments, `pons-access-ci`.
- **FR-004**: The second identity MUST NOT read any production secret, list or read any production
  server or network, read any other uat or dev secret, read any state store, or change anything
  anywhere. The one right it may hold outside uat and dev is seeing the names of the account's
  compartments, if the inventory needs it.

**Login keys**

- **FR-005**: A uat or dev server created after this change MUST accept exactly two login keys at first
  start: the owner's and the new one. It MUST NOT accept `pons-ci`.
- **FR-006**: Production's accepted login keys MUST NOT change, for running servers or for a server
  created later.
- **FR-007**: The change MUST NOT replace, restart or modify any server. No file that `prod`
  is built from may change, the drift check after the merge MUST report `prod` clean, and the plan for
  `dev` MUST show no change to its server.

**Private keys**

- **FR-008**: The private halves of both new keys MUST be generated outside this repository and MUST
  NOT appear in it, in state, in a plan, in a log or in an output. Only public halves are committed.

**Proof and tests**

- **FR-009**: A repeatable proof MUST exercise each pons identity separately and record, case by case,
  what is allowed and refused. For the production identity: every granted production secret and the
  production inventory allowed; uat's and dev's inventories and access tokens refused. For the second
  identity: both inventories and both access tokens allowed; every production secret granted to pons,
  the production inventory, the uat and dev tunnel tokens and every state store refused.
- **FR-010**: A refusal MUST count only when the error is an authorisation error and the target is known
  to exist, shown by another identity reading it in the same round of proofs. No secret value may be
  printed.
- **FR-011**: Automated tests that need no cloud access MUST fail if: the production identity gains a
  right in uat or dev; the second identity gains one in production, a right to change anything, or a
  secret other than `pons-access-ci`; production's login keys include the new key; uat's or dev's
  include `pons-ci`; or the two login keys are the same.

**Instructions and linked work**

- **FR-012**: The rotation instructions MUST cover all four keys (a cloud key and a login key in each
  set): where each private half is held, the steps, how running servers receive a new login key, and
  how to check that the old key is refused. The key inventory MUST list the second identity and its
  holder.
- **FR-013**: The contract with pons MUST state which set is for which environment, that the production
  set may be available only to runs from pons's `main` branch, and that pons must replace `pons-ci`
  with the new key on the running dev server. The proof record MUST keep that swap open until a login
  to dev with the new key works and one with `pons-ci` is refused.
- **FR-014**: Earlier statements that pons has one identity reaching all three environments (specs 001,
  005 and 010 and the bootstrap documentation) MUST be amended to match.

- **FR-015**: The contract with pons MUST forbid any git credential that can push to a repository on the
  dev server, whoever puts it there, for as long as uat and dev share a set. Read-only credentials are
  allowed.

### Key Entities

- **Production identity**: the existing pons cloud identity. Reads named production secrets and lists
  production servers; nothing else.
- **Test and development identity**: the second pons cloud identity. Lists uat and dev servers and
  reads one access token in each; nothing else.
- **Production login key** (`pons-ci`): accepted on `app` and `workers`, and on the running dev server
  until pons swaps it.
- **Test and development login key**: accepted on uat and dev servers created after this change, and on
  the running dev server once swapped.
- **Proof record**: the dated table of allowed and refused cases for each identity, plus the login-key
  checks on uat and production.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of the production secrets granted to pons, and the production server list, are
  refused to the test and development identity.
- **SC-002**: 100% of the production reads pons could make before the change still succeed with the
  production identity, and 0 reads in uat or dev do.
- **SC-003**: The test and development identity reads exactly 2 secrets, one in uat and one in dev, and
  lists the servers of exactly 2 environments.
- **SC-004**: A new uat server accepts exactly 2 login keys; a login with the production key is refused.
- **SC-005**: The new login key is accepted by 0 of the 2 production servers.
- **SC-006**: 0 servers are replaced or restarted, and production's plan shows 0 changes.
- **SC-007**: 0 private keys are present in this repository, its state or its logs.
- **SC-008**: All 4 keys have rotation steps, and rotating one set needs no step in the other.
- **SC-009**: The monthly cost of the change is 0 USD.

## Assumptions

- **pons does not run yet** (its repository holds only documents on 2026-12-14), so narrowing the
  existing identity interrupts no job, and one changeover is enough.
- **Splitting the credentials is half of the guarantee.** terra makes a set that cannot reach
  production; pons must keep the production set out of unmerged branches by holding it only in
  environments that accept `main`. That is pons's brief 1, and the goal is met only when both are done.
- The owner generates both new key pairs and puts the private halves into pons's GitHub environments
  for uat and dev, as for the existing keys.
- The running dev server is not replaced. terra sets login keys only at first start and leaves them to
  pons afterwards (spec 004), so pons swaps the key in place (decided 2026-12-14 in pons's brief 1).
- uat and dev share one set, so a branch run against uat could reach dev while dev is running. The
  owner accepted this on 2026-12-14 in pons's brief 1, to be revisited if anyone else can push. What
  keeps it from leading on to production is FR-015: work done on dev is pushed from elsewhere.
- The existing keys are not rotated: pons has never run, so no branch code has held them. If the owner
  suspects otherwise, they are rotated first under the instructions.
- Each environment already has its own access token, accepted only at its own login gate (specs 004, 005
  and 010), so no gate or token changes.
- The pons proof runs from the owner's laptop with each identity's own key, as spec 001 does, because
  those keys are not held by this repository's workflows.
- Staging runs on the production servers, so it belongs to the production set.
- Out of scope: pons's environments, workflows and inventory; the key swap on dev itself; the
  credentials of terra's own workflows; splitting uat from dev.
