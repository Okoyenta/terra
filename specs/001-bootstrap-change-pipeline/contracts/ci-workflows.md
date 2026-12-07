# Contract: CI workflows

## `checks.yml`

- **Triggers**: `push` (any branch), `pull_request` (including forks).
- **Credentials**: none. `OCI_*`, `CLOUDFLARE_*`, `TF_VAR_*` unset; outbound proxy set to an
  unroutable address for the test step.
- **Steps**: `pre-commit run --all-files` (fmt, validate, tflint, trivy, terraform-docs);
  `terraform test` in `bootstrap/` and every `modules/*/` with tests.
- **Result**: required status check on `main`.

## `plan.yml`

- **Triggers**: `pull_request` from the same repository only
  (`github.event.pull_request.head.repo.full_name == github.repository`).
- **Root detection**: changed paths → roots (`bootstrap/**` or `modules/{used by bootstrap}/**`
  → `bootstrap`; later `stacks/<s>/**` → `<s>`).
- **Environment**: `identity-plan` for `bootstrap` (owner approves the plan run),
  `everyday-plan` for `global`/`prod`/`dev`. `uat` is planned by its own workflow (brief 5).
- **Commands**: `terraform init` with `-backend-config` from environment secrets;
  `terraform plan -input=false -no-color -lock-timeout=5m -out=tfplan`. Never `-lock=false`,
  never `-target`.
- **Output**: one sticky PR comment per root:
  `### plan: <root>` · summary line `N to add, N to change, N to destroy` · list of replaced or
  destroyed addresses · collapsed full plan with sensitive values shown as `(sensitive value)`.
  Size-capped; overflow is attached as a job artifact (retention 7 days).
- **Concurrency**: `tfstate-<root>`, `cancel-in-progress: false`.

## `apply.yml`

- **Trigger**: `workflow_dispatch` only, by the owner, on `main` (constitution VI, Active
  Exception). Inputs: `root` (choice), `reviewed_plan` (required: the counts of the plan reviewed
  on the PR, `N to add, N to change, N to destroy`), `replace` (optional, newline-separated
  resource addresses, only for `bootstrap`).
- **Environment**: `identity-apply` (bootstrap), `everyday-apply` (global, prod, dev); deployment
  branch `main` only. No required reviewer while the plan lacks it; starting the run is the approval.
- **Commands**: plan to a file (with `-replace=<addr>` for each `replace` input), show it in the
  job summary, refuse unless its counts equal `reviewed_plan` (a plan with no changes applies
  nothing), then `terraform apply tfplan`. Never `-auto-approve` without the saved plan; never
  `-target`.
- **Concurrency**: shared with `plan.yml` per root.

## `scope-proof.yml`

- **Trigger**: `workflow_dispatch` only.
- **Jobs**: one per environment (`everyday-plan`, `everyday-apply`, `identity-plan`,
  `identity-apply`, `uat`, `dev-operator`), each running `scripts/scope-proof.sh <identity>`.
- **Output**: a table `case | expected | actual | pass` in the job summary; non-zero exit if any
  case fails. No case writes a resource on purpose; an unexpected successful create is deleted
  and fails the job.

## GitHub repository settings (manual, README checklist)

- Branch protection on `main`: pull request required, `checks.yml` required, no force push, no
  deletion, administrators included.
- Environments and reviewers exactly as [research.md R7](../research.md).
- Actions: forks' workflows need approval; `GITHUB_TOKEN` default read-only, `pull-requests:
  write` granted only to `plan.yml`.
