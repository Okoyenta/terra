# Implementation Plan: Dev Runs fabrica's Checks

**Branch**: `018-dev-ci-runner` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/018-dev-ci-runner/spec.md`

## Summary

Three contract documents let pons put a CI runner for fabrica on dev, and say what it must be walled off
from. Documents only, in one pull request.

- **dev's contract** (`docs/pons/dev-role.md`): the runner's user, its walls, memory and checks (R3, R4, R5).
- **Credentials contract** (`docs/pons/credentials.md`): the two credentials allowed, everything else
  forbidden, and registration by hand (R1, R2).
- **Note for fabrica** (`docs/fabrica/ci-runner.md`, new): which jobs may use the runner (R6, R7).
- **Runbook**: dev's processor and memory alarms name a CI job as a possible cause.

**Expected monthly cost**: 0 USD.

## Technical Context

**Language/Version**: Markdown

**Primary Dependencies**: none added. The rules rest on GitHub's documented behaviour (research.md)

**Storage**: N/A; no new secret

**Testing**: the walkthroughs in quickstart.md; pre-commit and `scripts/run-tests.sh` unchanged

**Target Platform**: dev, Ubuntu 24.04 arm64, run by pons

**Project Type**: Infrastructure-as-code repository; this feature touches its documents only

**Performance Goals**: none

**Constraints**: no `.tf`, workflow or script change; each rule stated in full once; the repository is
public, so nothing private in the documents

**Scale/Scope**: 1 new document, 5 edited, 1 pull request

No open NEEDS CLARIFICATION.

## Constitution Check

*GATE: passed before Phase 0 and re-checked after Phase 1. No exceptions.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Nothing rented is created. Registering the runner is a GitHub step by the owner, not an OCI or Cloudflare resource. |
| 2 | A1, free limits, cost (II) | PASS | dev's existing capacity; 0 USD. |
| 3 | Zero public exposure (III) | PASS | Outbound connections only; no address or port. |
| 4 | Isolation (IV) | PASS | No path to prod. The runner may never be registered from uat. |
| 5 | Modular (V) | PASS | No module changed. |
| 6 | Change safety (VI) | PASS | Nothing to apply; rollback is a revert. No uat run, as nothing server-level changes here. |
| 7 | Secrets, least privilege (VII) | PASS | The purpose of the change: two named credentials and no others. |
| 8 | Boundaries (VIII) | PASS | terra states rules; pons installs the runner; fabrica chooses its jobs. |
| 9 | Portability (IX) | PASS | The runner is GitHub's, for a repository already there; applications do not depend on it. |
| 10 | Observable (X) | PASS | No resource added. The runbook's dev entries are updated. |
| 11 | Simplicity (XI) | PASS | Documents only. Problem named: private repositories pay for CI. |

## Project Structure

### Documentation (this feature)

```text
specs/018-dev-ci-runner/
├── plan.md              # This file
├── research.md          # R1-R8
├── data-model.md        # credentials, walls, jobs
├── quickstart.md        # checks before merge
├── contracts/           # the wording to publish
│   ├── dev-role.md
│   ├── credentials.md
│   └── fabrica-ci-runner.md
├── checklists/requirements.md
└── tasks.md
```

### Files changed (repository root)

```text
docs/pons/dev-role.md            # new section; the auth: none reasoning corrected
docs/pons/credentials.md         # new section
docs/fabrica/ci-runner.md        # new
docs/runbook.md                  # server-cpu, server-memory: dev bullets
CLAUDE.md
terra Infrastructure Repository Build Guide.md   # item 11
```

**Structure Decision**: no new root, module, script or workflow.

## Complexity Tracking

No violations.
