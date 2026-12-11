# Contract: dev start/stop (`dev.yml`, `scripts/dev-power.sh`)

## `.github/workflows/dev.yml`

| Item | Contract |
|---|---|
| Triggers | `workflow_dispatch` input `action` ∈ {`start`, `stop`}; `schedule: "0 22 * * *"` ⇒ `stop` |
| Branch | `main` only (environment `dev-operator` accepts only `main`) |
| Environment / credential | `dev-operator`; no other secret, no Cloudflare or Terraform credential. The environment also holds the variable `DEV_COMPARTMENT_ID` (OCID of `ai/dev`, not secret): `dev-operator` cannot list compartments |
| Concurrency | `group: tfstate-dev`, `cancel-in-progress: false` (shared with `apply.yml` for dev) |
| Permissions | `contents: read` |
| Steps | checkout → OCI CLI config from the environment (`scripts/ci-oci-config.sh`) → `scripts/dev-power.sh "$ACTION"` → job summary |
| Summary | final state; after `start`: `https://code.appliedintelligent.com` and `ssh-dev.appliedintelligent.com`; on no-op: "dev already <state>" |
| Failure | non-zero exit fails the run; GitHub notifies (runbook `dev-power-failed`) |

## `scripts/dev-power.sh <start|stop>`

Environment: an OCI CLI profile (`OCI_CLI_PROFILE`, default `CI`); `DEV_COMPARTMENT_ID`, the OCID of
`ai/dev` (given, because `dev-operator` has no right to list compartments); optional
`GITHUB_RUN_URL` for the suppression description. Test hooks: `OCI_BIN`, `DEV_POWER_NOW`,
`DEV_POWER_POLL_SECONDS`, `DEV_POWER_GRACE_SECONDS` (default 600).

OCI allows **one** alarm-wide suppression per alarm and has no update (found 2026-12-11): replacing
one deletes the old and then creates the new, a gap of seconds. A suppression list the script cannot
read fails the run; it is never taken as "none".

1. In `DEV_COMPARTMENT_ID`, list instances with display name `dev-dev`, tag `env=dev`, not `TERMINATED`.
   Exactly one, else exit 2 ("expected one dev-dev instance, found N").
2. Find alarm `dev-dev-down` in `ai/dev`; exactly one, else exit 2.
3. `stop`:
   - state `STOPPED` ⇒ ensure a standing suppression exists with at least 30 days left (create one
     if missing or short), print "dev already stopped", exit 0.
   - otherwise replace any suppression on `dev-dev-down` with one from now to 89 days ahead (OCI
     allows at most 90 days from now),
     description `dev stopped by <run url>`; then `SOFTSTOP` and wait for `STOPPED` (timeout 20
     min).
4. `start`:
   - state `RUNNING` ⇒ print "dev already running", exit 0.
   - otherwise `START` and wait for `RUNNING` (timeout 15 min), keeping the standing suppression;
     after a 10-minute grace, while the agent's first samples arrive, delete it so the down alarm
     is armed again. An out-of-capacity error exits 3 with "no Arm capacity; try again later" and
     leaves the suppression in place.
5. Transitional states (`STARTING`, `STOPPING`): wait for the settled state, then apply the rule.
6. Exit codes: 0 done or no-op; 1 OCI call failed; 2 not exactly one instance or alarm; 3 capacity.

Used also by `apply.yml` after a dev apply that creates or replaces the instance (research R2):
`scripts/dev-first-boot.sh <actions> <tunnel id>`: `<actions>` is the saved plan's action list for
the dev instance (only the list is extracted; the plan's JSON holds secret values and is never
written out). On `create` it waits (max 20 min) for the dev tunnel to be healthy, then runs
`scripts/dev-power.sh stop` with the apply job's credential; the compartment and tunnel come from
the dev outputs `compartment_id` and `tunnel_ids`.

## `apply.yml` and others

| Workflow | Change |
|---|---|
| `apply.yml` | `root` choice adds `dev`; environment `everyday-apply`; capacity retry for dev as prod; after a successful dev apply whose saved plan's actions for `module.server["dev"].oci_core_instance.this` include `create` (a create or a replacement): wait for tunnel health, then `dev-power.sh stop` |
| `plan.yml` | dev planned with `everyday-plan`, concurrency `tfstate-dev`; no `allow-destroy` guard for dev |
| `drift.yml` | matrix `[global, prod, dev]` |
| `lock-providers.yml` | includes `stacks/dev` |
| `scope-proof.yml` | `dev-operator` cases extended (research R10) |
