# Feature Specification: Dev Runs fabrica's Checks — the contract that lets a CI runner onto the dev server

**Feature Branch**: `018-dev-ci-runner`

**Created**: 2026-12-30

**Status**: Draft

**Input**: User description: "Change the development server's contract so that our deployment repository
may install a CI runner for our application repository on it. The contract states that the runner serves
the application repository only, runs as its own user with no administrator rights and no access to the
owner's files, and has its own memory ceiling. It lists the credentials allowed on the server for it, the
runner's registration and each job's short-lived read-only token, and forbids any credential that can push
code, publish an image or open pull requests. It tells the application repository that only jobs needing
no secret and reading the code only may use the runner, and that image builds and the release bot stay on
GitHub's own runners. Nothing rented changes and no address is added. Done means: the contract documents
say all of this, the deployment repository can build its runner from them, and the cost is zero."

Source: `brainstorm/17-brainstorm-dev-ci-runner.md`. Needed by pons brief 10. In this spec, "pons" is the
deployment repository, "fabrica" the application repository, and "dev" the development server.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | None. Documents only: `docs/pons/dev-role.md`, `docs/pons/credentials.md`, a new note in `docs/fabrica/`, and the dev alarm entries in `docs/runbook.md`. |
| Resources added or changed | None. No server, address, route, port, secret, identity or alarm. |
| Monthly cost | 0 USD. The runner shares dev's existing 1 core, 6 GB and 50 GB, and dev already reaches GitHub through its own NAT gateway. |
| uat test required | No for this change: nothing on a server changes. pons rehearses its own change on uat, without registering a runner there (FR-011). |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - pons can build the runner from the contract (Priority: P1)

Whoever writes pons's runner reads dev's contract and finds everything terra has a say in: that a runner is
allowed, for which repository, what it must be walled off from, and what it may use. They do not have to
ask, or guess at a rule.

**Why this priority**: pons brief 10 is blocked until dev's contract allows the runner. This is the feature.

**Independent Test**: Go through pons brief 10 and its open questions with only the contract documents at
hand. Each point is answered by the contract or stated there to be pons's choice.

**Acceptance Scenarios**:

1. **Given** the contract, **When** pons looks up what the runner may serve, **Then** it finds fabrica only,
   and that pons and terra must never get a runner.
2. **Given** the contract, **When** pons designs the runner's user, **Then** it finds that the user has no
   administrator rights and which things on dev it must not reach, by any route.
3. **Given** the contract, **When** pons sets memory limits, **Then** it finds that the runner needs its own
   ceiling, what the ceilings together must leave free, and that the figure is pons's to choose.
4. **Given** a finished runner, **When** pons follows the contract's checks, **Then** each wall has a check
   that shows whether it holds.

---

### User Story 2 - No credential that can push or publish reaches dev (Priority: P1)

The owner can read one list of what the runner may hold on dev. Everything else is forbidden, so a runner
on dev never becomes a way to `main`, to a published image or to production.

**Why this priority**: uat's branch code shares dev's credentials. A credential on dev that can push would
lead to `main` and the production set. A runner is a new way for one to arrive there.

**Independent Test**: Take each credential fabrica or pons uses today and look it up in the contract. Each is
clearly allowed or clearly forbidden on dev.

**Acceptance Scenarios**:

1. **Given** the credentials contract, **When** the allowed list for the runner is read, **Then** it has
   exactly two items: the runner's own registration, and each job's short-lived read-only token.
2. **Given** the image publishing login, a token that can push code, or one that can open pull requests in
   any repository, **When** it is looked up, **Then** the contract forbids it on dev, including for the
   length of one job.
3. **Given** a credential that can register runners by itself, **When** it is looked up, **Then** the
   contract forbids keeping it on dev.

---

### User Story 3 - fabrica knows which jobs may use the runner (Priority: P2)

Whoever writes a workflow in fabrica can tell from one short note whether a job may run on dev, and what the
workflow must declare.

**Why this priority**: dev cannot refuse a job that brings a secret or a stronger token. That choice is made
in fabrica's workflows and settings, so the rule only works if fabrica has it. It is second because fabrica
acts after the runner exists.

**Independent Test**: Sort these jobs using only the note: lint, unit tests, an image build, the release bot,
and a test that needs a secret. The first two may use dev; the other three may not.

**Acceptance Scenarios**:

1. **Given** a job that needs no secret and only reads the code, **When** it is checked against the note,
   **Then** it may use the runner, and the note says what the workflow must declare.
2. **Given** an image build, a publishing step, the release bot, or any job with a secret or a right to
   write, **When** it is checked, **Then** it must stay on GitHub's own runners.
3. **Given** that fabrica is public, **When** someone wants to register the runner, **Then** the note and
   the pons contract both say fabrica must be made private first.

---

### Edge Cases

- **The editors ask for no password on dev itself.** VS Code in the browser trusts anything already on the
  server, because only the login in front of its address protects it. A job that could reach it locally
  would act as the owner, administrator rights included, although it runs as another user. Separate file
  permissions are therefore not enough (FR-004).
- **The server's cloud identity.** Any program on dev can ask for it, and it can read dev's tunnel
  credential. A job must not be able to use it (FR-004).
- **fabrica is public today** (checked 2026-12-30). A runner for a public repository can run a stranger's
  code. Making fabrica public again later has the same effect, so the runner must be removed first.
- **A job reads the runner's registration.** The job and the runner are not fully walled off from each other.
  The most it gains is the ability to receive jobs meant for this runner, whose tokens can only read.
- **Something is left behind by a job.** Jobs share one runner, so a later job may see an earlier one's
  files. None may hold a secret, which is one more reason for the rule.
- **A job on dev leaves a cache or file that an image build picks up.** Tampered content could then reach a
  published image without any credential on dev, so publishing jobs must not use either (FR-013).
- **Anyone who can push to fabrica can run code on dev.** Today that is the owner only.
- **A job uses all of dev's processor time or disk.** The memory ceiling does not cover these. Dev's
  processor and memory alarms may now mean a CI job, and the runbook must say so.
- **dev is stopped.** Jobs for the runner wait until dev starts. Nothing in terra starts it for them.
- **uat runs the same pons role.** A runner registered from uat would give fabrica's jobs to a throwaway
  server, so it is forbidden.

## Requirements *(mandatory)*

### Functional Requirements

**What dev's contract with pons must say**

- **FR-001**: It MUST allow pons to install one CI runner on dev, registered to fabrica alone, and MUST say
  that installing, running, updating and removing it is pons's work.
- **FR-002**: It MUST forbid a runner for any other repository, naming pons and terra: both are public, so a
  stranger's pull request could run on dev. It MUST require fabrica to be private before the runner is
  registered, and the runner to be removed before fabrica is ever made public.
- **FR-003**: It MUST require the runner and its jobs to run as their own user, used for nothing else, with
  no administrator rights and no way to gain them.
- **FR-004**: It MUST forbid the runner's user every route to the owner's files, sign-ins and session, and
  name those that file permissions do not close: the two editors' local ports, and the server's cloud
  identity. It MUST also forbid reading or changing the tunnel software and its credential. How each
  route is closed is pons's choice.
- **FR-005**: It MUST require a memory ceiling for the runner and its jobs together, separate from the
  editors'. All ceilings on dev together MUST leave room within 6 GB for the operating system and the
  tunnel software. The figures are pons's choice.
- **FR-006**: It MUST say that the runner only makes outbound connections: no address, route or open port is
  added for it, and dev still has no path to production or its databases.
- **FR-007**: It MUST give a check for each of FR-003 to FR-006, with the result to expect, in the style of
  the contract's existing checks.

**What the credentials contract must say**

- **FR-008**: It MUST list the only two credentials allowed on dev for the runner: the runner's own
  registration, and the short-lived token GitHub gives each job, limited to reading fabrica's code.
- **FR-009**: It MUST forbid on dev, even for the length of one job, any credential that can push code,
  publish an image or open pull requests, naming fabrica's image publishing login and its release bot's
  credential. It MUST also forbid a credential that can register runners. The existing rule against
  credentials that can push MUST stay, with its reason.
- **FR-010**: It MUST say how the runner is registered: by the owner, by hand, once, with a one-time code
  from fabrica's settings that never appears in a repository, a log or a command line. terra provides no
  secret for it.
- **FR-011**: It MUST forbid registering a runner from uat, including during a rehearsal of the same role.

**What the note for fabrica must say**

- **FR-012**: It MUST say that only jobs that use no secret and only read the code may target the runner, and
  what the workflow must declare for that. It MUST require fabrica's default for job tokens to be read-only.
- **FR-013**: It MUST say that image builds, publishing and the release bot stay on GitHub's own runners, and
  that they never use a cache or file produced by a job on dev.
- **FR-014**: It MUST state that dev cannot enforce these two rules, that fabrica's workflows and settings
  do, and that anyone who can push to fabrica can run code on dev, so that right stays with the owner.
- **FR-015**: It MUST state what a job can count on: an Arm server with 1 core shared with the editors, a
  memory ceiling, no path to production, and jobs that wait while dev is stopped.

**Across the documents**

- **FR-016**: The documents MUST agree with each other and link to each other, each rule being stated in full
  in one place. They MUST say that changing them is a linked change in the repositories they bind.
- **FR-017**: The runbook's entries for dev's processor and memory alarms MUST name a CI job as a possible
  cause and say what to do about it.
- **FR-018**: This feature MUST NOT change any rented resource, address, credential, permission or stack
  output. Every stack's plan MUST stay as it was.

### Key Entities

- **Runner**: one program on dev that takes fabrica's jobs. Installed by pons, registered by the owner.
- **Runner's user**: the account the runner and its jobs use, walled off from the owner's.
- **Registration**: what identifies the runner to GitHub. Stays on dev; can only receive jobs.
- **Job token**: given by GitHub to one job, short-lived, limited here to reading fabrica's code.
- **Contract documents**: dev's contract and the credentials contract for pons, and the note for fabrica.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Every point and open question in pons brief 10 is answered by the contract or named there as
  pons's choice, with none left to ask terra.
- **SC-002**: 100% of the credentials fabrica and pons use today can be classed as allowed or forbidden on dev
  from the credentials contract alone, and exactly two are allowed for the runner.
- **SC-003**: The five sample jobs of User Story 3 are sorted correctly using only the note for fabrica.
- **SC-004**: Each wall the contract requires has a check with an expected result.
- **SC-005**: The change adds, changes and destroys zero resources, and the monthly bill stays 0 USD.

## Assumptions

- **Registration by hand** is the default chosen for brief 17's open question. The alternative, a code in
  dev's vault, would add a secret, which "nothing rented changes" rules out, and the code expires within the
  hour. The runner stays registered between jobs, because registering anew for each job needs a credential
  that can add runners.
- **The free-allowance note does not change** (brief 17's other question): the runner uses capacity dev
  already has. What changes is who shares it, which FR-005 and FR-015 cover.
- The owner accepts that code from any fabrica branch runs on dev, behind these walls.
- terra writes the rules and cannot enforce them on the server. pons proves the walls in its own proof
  record when it builds the runner.
- pons keeps the choices its brief 10 leaves open: memory figures, pinning and updates, labels, and whether
  dev gets a database for tests.
- Out of scope: installing the runner (pons brief 10); fabrica's workflows and settings (fabrica); making
  fabrica private (the owner); changing how the editors sign in.
