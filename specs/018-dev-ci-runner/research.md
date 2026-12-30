# Research: Dev Runs fabrica's Checks

GitHub's behaviour was read on 2026-12-30 from its documentation:
[runner reference](https://docs.github.com/en/actions/reference/runners/self-hosted-runners),
[adding runners](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners),
[secure use](https://docs.github.com/en/actions/reference/security/secure-use).
dev's current setup was read from pons's `dev` role and terra's boot script, not from the server.

## R1. Registration

- **Decision**: the owner registers the runner by hand, once, typing the one-time code at the prompt.
- **Rationale**: the code lasts one hour, so a stored copy is useless. No secret is needed from terra.
- **Alternatives considered**: the code in dev's vault (a new secret, always expired); a credential that
  creates codes (it can add runners, and dev would hold it).

## R2. One lasting runner, not one per job

- **Decision**: the runner stays registered between jobs.
- **Rationale**: one per job must register again each time, which needs a credential on dev that can add
  runners.
- **Accepted cost**: GitHub warns that untrusted code can compromise a lasting runner for good. Only the
  owner can push to fabrica, no job there holds a secret, and the walls limit what a bad job reaches.

## R3. Walls that a separate user does not provide

- **Decision**: name three routes that file permissions leave open, and leave the method to pons.
- **Rationale**:
  - code-server listens on 127.0.0.1:8080 with `--auth none`. Any local user who reaches it acts as
    `ubuntu`, who has administrator rights. T3 Code listens on 127.0.0.1:3773 and may ask for a one-time
    pairing; it gets the same wall and is not relied on to refuse.
  - The metadata service at 169.254.169.254 gives any local program the server's cloud identity, which may
    read the vault's `server-*` secrets, dev's tunnel token included. pons already refuses it to
    containers for this reason, but not to users of the server itself.
- **Already closed**: the tunnel token on disk is in a root-only file and never on a command line.
- **Alternatives considered**: a password on code-server (a second login for the owner, and it leaves the
  other routes open); a container for the runner (Docker is not on dev).

## R4. Memory

- **Decision**: require a separate ceiling and state the constraint, not a figure.
- **Rationale**: pons allows the editors 2 GB and agents 3 GB out of 6 GB, and saw the server stall when
  agents had 3.5 GB. A runner ceiling on top of those does not fit, so pons must share or re-split. The
  figures live in pons.

## R5. Version

- **Decision**: pons may pin the version. The contract states the consequence.
- **Rationale**: GitHub gives no jobs to a runner more than 63 days behind a newer version.

## R6. What fabrica must declare

- **Decision**: `permissions: contents: read` in the workflow, no secrets, no `environment`, and a read-only
  default for job tokens in fabrica's settings.
- **Rationale**: the workflow sets a job's rights; dev cannot refuse a job. The default catches a workflow
  that forgets to declare them.

## R7. Caches and artifacts

- **Decision**: jobs that build or publish never use a cache or artifact produced by a job on dev.
- **Rationale**: GitHub's caches are shared between a branch's jobs. Tampered content from dev could enter a
  published image without a credential ever being on dev.

## R8. Order

- **Decision**: fabrica must be private before registration.
- **Rationale**: fabrica was public on 2026-12-30, and GitHub advises almost never using such runners with a
  public repository. Its jobs are free on GitHub's runners until it is private, so waiting costs nothing.
