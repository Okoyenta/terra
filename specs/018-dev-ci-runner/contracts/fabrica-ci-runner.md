# Contract: `docs/fabrica/ci-runner.md`

The whole document to publish. Links are written for the published place.

<!-- begin section -->
# CI runner on dev: what fabrica may run there

Spec 018 (`specs/018-dev-ci-runner`), with pons brief 10. Changing this is a linked change in terra, pons and
fabrica. pons installs the runner on the dev server; this note says which of fabrica's jobs may use it.

**dev cannot refuse a job.** It runs whatever fabrica sends, so fabrica's workflows and settings are what
enforce these rules.

| # | Rule |
|---|---|
| C1 | Only a job that **uses no secret** and **only reads the code** may target the runner: lint, type checks, unit tests. |
| C2 | A workflow with such a job declares `permissions: contents: read`, and the job names no `secrets.*` and no `environment`. |
| C3 | Image builds, publishing (images, sites and web apps), the release bot, and any job that needs a secret or a write right stay on **GitHub's own runners**. |
| C4 | A job that builds or publishes never restores a cache or downloads an artifact that a job on dev produced. Otherwise tampered content could reach a release. |
| C5 | fabrica's settings: job tokens are **read-only by default**, and workflows from forks do not run. |
| C6 | fabrica is **private before** the runner is registered. Remove the runner before ever making fabrica public. |
| C7 | Only the owner can push to fabrica. Anyone who can push, on any branch, can run code on dev. |

A job that breaks C1 to C3 puts a forbidden credential on dev
([credentials.md](../pons/credentials.md#the-ci-runner-on-dev)). Treat that credential as exposed: rotate it
first, then fix the workflow.

## What a job can count on

- Arm (`arm64`), Ubuntu 24.04, 1 core shared with the owner's editors, and a memory ceiling that pons sets. A
  job that needs more stays on GitHub's runners.
- Outbound internet; no path to production or its databases; no Docker.
- One lasting runner, so a job may find files from an earlier one. Start from a clean checkout.
- If dev is stopped, jobs wait and fail after 24 hours. Start dev with terra's `dev` workflow.
- The labels to target come from pons.

```yaml
permissions:
  contents: read
jobs:
  lint:
    runs-on: [self-hosted, <labels from pons>]
```
<!-- end section -->
