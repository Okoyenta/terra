# Contract: uat workflows and checks

## `uat.yml`

- **Trigger**: `workflow_dispatch` only. Input `action` (choice: `create`, `destroy`, required).
  The branch is GitHub's "Use workflow from" selector; any branch is allowed.
- **run-name**: `uat <action> <ref_name> <sha7>`.
- **Environment**: `uat`: deployment branches **all**, no reviewer. Holds only the `terraform-uat`
  OCI key and the `terraform-state-uat` backend config. No Cloudflare, Better Stack, everyday or
  identity secret. No repository-level secret grants anything (checked in the proof). The
  `*-apply` environments accept `main` only; the `*-plan` environments accept any same-repository
  branch (spec 001 R7).
- **Permissions**: `contents: read`, `statuses: write`.
- **Concurrency**: `group: uat`, `cancel-in-progress: false` (shared with the reaper).
- **create**:
  1. Guard (R7): if the uat state holds resources (`terraform show -json`) or `ai/uat` holds any
     VCN or instance, stop with exit 1 and print the existing `branch`, `commit`, `created_at` and
     the reaper deadline. Nothing changes.
  2. `terraform init` (partial backend config), `terraform plan -input=false -lock-timeout=5m
     -out=tfplan` with `TF_VAR_run_branch`, `TF_VAR_run_commit`.
  3. `scripts/capacity-retry.sh run stacks/uat "<the plan's own counts>"`: saved-plan apply,
     retries only on "Out of host capacity", next AD, at most 3 attempts.
  4. A NAT-gateway limit error is reported with a pointer to runbook `uat-nat-limit`.
  5. Job summary: handover table (ssh hostname, private IPs, instance ids, tags, compartment,
     `access_secret_id`, branch, commit, created_at, reaper deadline).
  6. Commit status `uat-tested` = `success`, description `uat create <run url>`, on `github.sha`.
- **destroy**: read `commit` from outputs; check it out (fall back to `main`, saying so);
  `terraform plan -destroy -out=tfplan`; `terraform apply tfplan`; then list `ai/uat` VCNs and
  instances: any left → exit 1 ("orphan"). With no uat: succeed, "nothing to destroy".
- **Never**: `-target`, `-lock=false`, `terraform state` subcommands.

## `uat-reaper.yml`

- **Trigger**: `schedule: "17 * * * *"` and `workflow_dispatch`. Runs from `main`.
- **Environment / concurrency**: `uat` / `group: uat`.
- **Steps**: `scripts/uat-age.sh list` (OCI `time-created` of VCNs and instances in `ai/uat`) →
  `scripts/uat-age.sh decide <now> <times…>` → `nothing` | `keep` | `expired`. On `expired`, the
  same destroy steps as `uat.yml destroy`. Summary: decision, ages, what was destroyed.
- **Failure**: the run fails; GitHub notifies the owner (runbook `uat-reaper-failed`).

## `scripts/uat-age.sh decide` (pure)

| Input | Output |
|---|---|
| no times | `nothing` |
| all times ≥ now − 3 h and ≤ now | `keep` |
| any time < now − 3 h | `expired` |
| any time unparseable | `expired` |
| any time > now + 5 min (clock skew allowance) | `expired` |

Tested by `scripts/tests/uat-age.test.sh` with the boundary cases 2 h 59 min (keep) and
3 h 01 min (expired).

## `checks.yml` job `uat-required`

- **Runs on**: `pull_request` from the same repository.
- **Permissions**: `statuses: write`, `contents: read`.
- **Steps**: `scripts/server-level.sh origin/<base> HEAD` prints the matching paths from
  `scripts/server-level-paths.txt`. Sets commit status `uat-tested` on the head SHA:
  `success` "not server-level" when empty, otherwise `failure` "needs uat create on <sha7>".
- `scripts/server-level-paths.txt`: `modules/network/`, `modules/server/`, `stacks/uat/`.

## `plan.yml` (changed)

- Root `uat` (found by `scripts/changed-roots.sh`) plans in environment `uat` with concurrency
  group `uat` (shared with the button and the reaper); every other root is unchanged.

## `apply.yml` / `drift.yml` (unchanged)

- `uat` is not a choice in `apply.yml` and not in `drift.yml`. global's drift covers the permanent
  uat pieces.

## PR template (changed)

- Server-level checkbox: "uat create run: <link>; pons run on uat: <link>".
