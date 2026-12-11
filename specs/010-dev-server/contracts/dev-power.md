# Contract: dev start/stop (`dev.yml`, `scripts/dev-power.sh`)

## `.github/workflows/dev.yml`

| Item | Contract |
|---|---|
| Triggers | `workflow_dispatch` input `action` ∈ {`start`, `stop`}; `schedule: "0 22 * * *"` ⇒ `stop` |
| Branch | `main` only (environment `dev-operator` accepts only `main`) |
| Environment / credential | `dev-operator`; no other secret, no Cloudflare or Terraform credential |
| Concurrency | `group: tfstate-dev`, `cancel-in-progress: false` (shared with `apply.yml` for dev) |
| Permissions | `contents: read` |
| Steps | checkout → OCI CLI config from the environment (`scripts/ci-oci-config.sh`) → `scripts/dev-power.sh "$ACTION"` → job summary |
| Summary | final state; after `start`: `https://code.appliedintelligent.com` and `ssh-dev.appliedintelligent.com`; on no-op: "dev already <state>" |
| Failure | non-zero exit fails the run; GitHub notifies (runbook `dev-power-failed`) |

## `scripts/dev-power.sh <start|stop>`

Environment: an OCI CLI profile; `DEV_COMPARTMENT` name path `ai/dev` resolved by name;
optional `GITHUB_RUN_URL` for the suppression description.

1. Resolve `ai/dev`; list instances with display name `dev-dev`, tag `env=dev`, not `TERMINATED`.
   Exactly one, else exit 2 ("expected one dev-dev instance, found N").
2. Find alarm `dev-dev-down` in `ai/dev`; exactly one, else exit 2.
3. `stop`:
   - state `STOPPED` ⇒ ensure a standing suppression exists with at least 30 days left (create one
     if missing or short), print "dev already stopped", exit 0.
   - otherwise create an alarm-level suppression on `dev-dev-down` from now to 89 days ahead (OCI
     allows at most 90 days from now),
     description `dev stopped by <run url>`; then `SOFTSTOP` and wait for `STOPPED` (timeout 20
     min).
4. `start`:
   - state `RUNNING` ⇒ print "dev already running", exit 0.
   - otherwise delete every suppression on `dev-dev-down`, create one ending now + 15 min, then
     `START` and wait for `RUNNING` (timeout 15 min). An out-of-capacity error exits 3 with
     "no Arm capacity; try again later".
5. Transitional states (`STARTING`, `STOPPING`): wait for the settled state, then apply the rule.
6. Exit codes: 0 done or no-op; 1 OCI call failed; 2 not exactly one instance or alarm; 3 capacity.

Used also by `apply.yml` after a dev apply that creates or replaces the instance (research R2):
`scripts/dev-power.sh stop` with the apply job's credential, after `scripts/dev-first-boot.sh`
waits (max 20 min) for the dev tunnel to be healthy.

## `apply.yml` and others

| Workflow | Change |
|---|---|
| `apply.yml` | `root` choice adds `dev`; environment `everyday-apply`; capacity retry for dev as prod; after a successful dev apply whose saved plan's actions for `module.server["dev"].oci_core_instance.this` include `create` (a create or a replacement): wait for tunnel health, then `dev-power.sh stop` |
| `plan.yml` | dev planned with `everyday-plan`, concurrency `tfstate-dev`; no `allow-destroy` guard for dev |
| `drift.yml` | matrix `[global, prod, dev]` |
| `lock-providers.yml` | includes `stacks/dev` |
| `scope-proof.yml` | `dev-operator` cases extended (research R10) |
