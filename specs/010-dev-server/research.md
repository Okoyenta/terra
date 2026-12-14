# Research: Stopped-by-default dev server (spec 010)

Each decision names what was chosen, why, and what was rejected. Items marked **verify** are
checked in the first real run (quickstart.md) and each has a fallback.

## R1. Running state is not drift

- **Decision**: the server module keeps leaving `oci_core_instance.state` unset. The provider marks
  it Optional + Computed, so an unset `state` never produces a diff, running or stopped. No module
  change. A test asserts the dev stack's mocked plan with a stopped instance has no change, and the
  stack never sets `state`.
- **Verify**: a real dev plan with the server stopped and again running is empty (quickstart 4).
- **Fallback**: add `state` to the module's `ignore_changes`. That is a server-module change: it
  needs its own uat run (constitution VI) and leaves prod's behaviour unchanged.
- **Rejected**: `ignore_changes` in the dev stack (not possible: the resource is inside the module);
  managing `state` from a variable (every button press would become drift).

## R2. The server ends its first creation stopped

- **Decision**: the server is created running, as everywhere else, so its first boot completes:
  cloud-init reads the tunnel token and installs `cloudflared`. After a dev apply whose saved plan
  creates or replaces `module.server["dev"].oci_core_instance.this`, `apply.yml` waits until the dev
  tunnel reports healthy (Cloudflare tunnel status, read with the apply job's Cloudflare token; at
  most 20 minutes), then runs `scripts/dev-power.sh stop` with the apply job's own OCI credential.
  If the tunnel is not healthy in time, the script stops the server anyway and the job fails
  visibly, pointing to runbook `tunnel-down`.
- **Rejected**: `state = "STOPPED"` at creation. The provider stops the instance as soon as it is
  running, which interrupts the one-time first-boot script; whether cloud-init reruns an interrupted
  user script on the next boot is not something to depend on. It is also a module change.
- **Rejected**: leaving the first stop to the 22:00 run (up to a day of running for nothing, and
  FR-008 asks for "ends stopped").

## R3. A deliberate stop raises no alarm; a real failure still does

The module's `down` alarm is `CpuUtilization[1m].absent()` for 5 minutes, which fires on any stop.

- **Decision**: OCI **alarm suppressions**, separate objects attached to an alarm, set and cleared
  by `scripts/dev-power.sh`:
  - **stop**: before stopping, create an alarm-wide suppression on `dev-dev-down` from now until
    89 days ahead (start and end must lie within 90 days of the current time), described "dev
    stopped by <run url>". A stop on an already-stopped dev renews it when under 30 days remain, so
    the nightly run keeps it alive.
  - **start**: start dev, keep the standing suppression for a 10-minute grace after it runs (the
    agent's first samples), then delete it. (First designed as a 15-minute replacement created
    before the old one was deleted; OCI allows one alarm-wide suppression per alarm and has no
    update, found 2026-12-11, so replacements are delete-then-create.)
  - CPU and memory alarms need nothing: threshold queries do not fire on missing data.
  The alarm resource itself is unchanged, so Terraform sees no drift, and prod's alarms and the
  module are untouched. While dev runs, a hang, crash or unrequested stop raises `down` on
  `dev-alerts` as for prod.
- **Found 2026-12-10 (T004)**, from Oracle's Monitoring policy reference
  (`Content/Identity/Reference/monitoringpolicyreference.htm`) and "Suppressing a Single Alarm"
  (`Content/Monitoring/Tasks/create-alarm-suppression.htm`): the suppression operations fall under
  the `alarms` resource type; the one listed (`RemoveAlarmSuppression`) needs `ALARM_UPDATE`, which
  only `manage alarms` grants. Monitoring has no per-alarm condition variable (only
  `target.metrics.namespace`). Suppression times must lie within 90 days of now; dimension-specific
  suppressions need split messages, alarm-wide ones do not. Grant chosen: `manage alarms in
  compartment ai:dev` except `ALARM_CREATE`, `ALARM_DELETE`, `ALARM_MOVE` (fallback a, applied).
  Whether `CreateAlarmSuppression` needs a permission beyond `ALARM_UPDATE` is proved by the first
  dev.yml stop. **Found 2026-12-11**: it does. With create, delete and move excluded the first stop
  (dev.yml run 48760533202) got `NotAuthorizedOrNotFound` on `create_alarm_suppression`. Grant now:
  `manage alarms in compartment ai:dev` except `ALARM_MOVE`, plus `read metrics in compartment
  ai:dev`; `scope-proof.sh` proves it by creating and deleting a 1-minute suppression.
- **Verify**: (a) the IAM grant that allows creating and deleting alarm suppressions, scoped to
  `ai:dev` (OCI's SDK docs do not list it; the alarm suppression resource is expected under
  `alarms`); (b) that the provider does not report a suppression object as a change to the alarm
  (its legacy inline `suppression` attribute is separate); (c) the longest suppression allowed.
- **Fallbacks**: (a) if suppressions need `manage alarms`, grant `use alarms` or `manage alarms` in
  `ai:dev` only, restricted by `target.alarm.id` when supported, and record the wider right in the
  plan's Complexity Tracking; (b) if a suppression shows as drift, switch dev's down signal by a
  new server-module input to `oci_compute_infrastructure_health/instance_status` (no value when
  stopped, 1 when down by an infrastructure fault; Oracle docs), which catches infrastructure faults
  but not a hung OS. That is a module change needing a uat run; prod keeps its query. (c) If the
  maximum is short, the nightly run renews the suppression while dev is stopped.
- **Rejected**: disabling the alarm from the workflow (`is_enabled` is in code: drift); no down
  alarm for dev (FR-016); a `check`/schedule-aware alarm (OCI alarms read metrics only).

## R4. The start/stop workflow

- **Decision**: `.github/workflows/dev.yml`:
  - `workflow_dispatch` with input `action: start | stop`; `schedule: "0 22 * * *"` runs `stop`
    (clarification Q1).
  - Environment `dev-operator` (accepts `main` only, spec 001 research): the only credential it
    receives. No Terraform, no state, no Cloudflare token.
  - `concurrency: tfstate-dev`, the group `apply.yml` uses for dev, so start, stop, the nightly stop
    and dev applies never overlap (FR-011).
  - Runs `scripts/dev-power.sh <action>`: finds the one instance `dev-dev` in `ai/dev` by name and
    tag, exits 0 with "already <state>" when nothing is to be done, otherwise sets or clears the
    suppression (R3), sends `START` or `SOFTSTOP` and waits for `RUNNING` or `STOPPED`. After a
    start the summary lists `code.appliedintelligent.com` and `ssh-dev`.
  - A failure fails the run; GitHub emails the actor (button) or the schedule's last editor
    (nightly), as `uat-reaper.yml` (runbook `dev-power-failed`).
- `SOFTSTOP` lets the OS shut down cleanly; OCI powers the instance off if it has not stopped in 15
  minutes.
- Capacity: `START` of a stopped A1 instance can fail with out-of-capacity; the script fails plainly
  with that message (spec US1 scenario 6), and the owner retries.
- **Rejected**: a schedule in Terraform or OCI (OCI has no free instance scheduler for this; a
  Function adds a service); starting from any branch (the credential is held for `main` only).

## R5. Cloudflare: tunnel, hostnames and Access live in the dev stack

- **Decision**: as prod, the dev stack has the Cloudflare provider (everyday token, which already
  covers global, prod and dev) and reads global's `zone_ids` through `terraform_remote_state`
  (allowed: global may be read). It calls, unchanged:
  - `modules/access` with `env = "dev"`: policies `dev-people` and `dev-ci`, the `dev-ci` service
    token stored as `pons-access-ci` in the dev vault, and its expiry alert;
  - `modules/tunnel` for role `dev` with routes `ssh-dev` → `ssh://localhost:22`
    (`people-and-ci`), `code` → T3 Code's local port and `vscode` → code-server's (both `people`), and
    `alert_on_down = false` (FR-016).
- Each interface's port is a route value in `servers.tf`: T3 Code `http://localhost:3773`, VS Code
  (code-server, added 2026-12-11) `http://localhost:8080`, code-server's default; T3 Code's port
  (**verify** against pons's `dev` role before PR 3 merges); changing it later is a linked pons
  change.
- **Rejected**: permanent pieces in global as uat does. uat needs that because its runs hold no
  Cloudflare credential; dev is applied from `main` with the everyday credential, like prod.

## R6. global accepts the hostnames dev owns

- **Decision**: `stacks/global/domain_appliedintelligent_com.tf` adds `ssh-dev` and `code` to
  `records_owned_elsewhere` (owner `dev:tunnel`). Applied before dev, so global's checks never fail
  on dev's records. Its own PR.

## R7. Network and isolation

- **Decision**: `modules/network` unchanged: `env = "dev"`, `10.30.0.0/16`, one subnet
  `dev = 10.30.1.0/24`, its own NAT and service gateways (one NAT gateway per VCN works, settled
  2026-12-08), no internet gateway, emptied default list, closed bastion (`192.0.2.1/32`). The
  server joins `internal` only, never `db-client`.
- No peering, DRG or LPG exists in dev; prod's `mysql` NSG admits only `db-client` members of prod's
  VCN. The AI PostgreSQL does not exist yet; whatever its home, it is inside prod's 10.10.0.0/16 or
  another environment's network that dev is not peered with, so the proof tests the whole prod range
  rather than one address.
- The dev server identity (dynamic group `dev-servers`) reads only `server-*` secrets in `ai:dev`
  (spec 006 narrowing); it cannot read `pons-access-ci` in dev, nor anything in prod or uat.

## R8. Server size and cost cap

- **Decision**: `servers` holds exactly one entry, `dev`: 1 core, 6 GB, 50 GB, subnet `dev`.
  Validations as uat: per-entry Arm rules, and a cap of 1 core, 6 GB and 50 GB, so prod (2, 12,
  150) + dev (1, 6, 50) + a uat run (1, 6, 50) stays at the 4-core, 24 GB allowance and dev's disk
  keeps prod + dev at 200 GB. Cost: **0 USD** (clarification Q2).

## R9. Pipeline

- `apply.yml`: `dev` added to the `root` choices; the capacity retry (`scripts/capacity-retry.sh`)
  applies to dev as to prod; the first-creation stop (R2) runs after a dev apply.
- `plan.yml`: dev is planned with `everyday-plan` when `stacks/dev/**` or a module it uses changes
  (`scripts/changed-roots.sh`). The `allow-destroy` guard stays prod/global only (dev is not
  data-bearing; the PR states any replacement, spec edge case).
- `drift.yml`: matrix `[global, prod, dev]` (FR-014).
- `lock-providers.yml` covers the new root.

## R10. Proofs after apply

- **Isolation** (FR-020, SC-002), run on the dev server over `ssh-dev`: TCP connects with a 5-second
  timeout to each prod server's private IP on 22, the MySQL address 10.10.2.20 on 3306, and a sweep
  of 10.10.1.0/24 and 10.10.2.0/24 on 22, 3306 and 5432; all must fail. With the instance principal,
  read a prod `server-*` secret and a uat one by id; both refused.
- **dev-operator scope**: `scripts/scope-proof.sh dev-operator` gains cases: power actions and
  suppressions on dev succeed; updating the instance, terminating it, reading a secret, reading the
  state bucket, listing prod instances, and suppressing a prod alarm are refused.
- Results go to `docs/proofs/0010-dev-server.md`.

## R11. Tests (plan only)

- `stacks/dev/tests/dev.tftest.hcl` (mock providers, as prod and uat): modules used, CIDRs,
  compartment and vault by name, no internet gateway, own NAT, no public IP, legacy IMDS off, tags,
  `state` not set, alarms on `dev-alerts`, `alert_on_down = false`, `code` route `people`, `ssh-dev`
  `people-and-ci`, servers validations (one `dev` entry; caps).
- `scripts/tests/dev-power.test.sh`: a stub `oci` on `PATH` records calls; table cases for start and
  stop from each state, "already" no-ops, suppression before stop and short suppression after
  start, more or fewer than one instance found (fail), and a failed action (fail).
- `bootstrap/tests/invariants.tftest.hcl`: the new dev-operator and pons statements.

## R12. Handover to pons

- Outputs: `server_private_ips`, `inventory_tags`, `access_ci_secret_id`, `tunnel_token_secret_ids`
  (ids only), `ssh_hostnames`, `code_hostname`. pons reads `pons-access-ci` in `ai:dev` (new
  bootstrap statement). pons's `dev` role must find the server running: the owner presses start
  first; pons does not get the dev-operator credential. (Amended by spec 011: the read now belongs to
  `pons-uat-dev`; `pons` is production only.)

## R13. PR order

1. **bootstrap**: dev-operator gains the alarm-suppression right in `ai:dev` (R3) and `read alarms`
   to find the alarm by name; pons may read `pons-access-ci` in `ai:dev`. Tests and scope-proof
   cases. Applied first.
2. **global**: `ssh-dev` and `code` in `records_owned_elsewhere` (R6).
3. **dev**: `stacks/dev`, `dev.yml`, `scripts/dev-power.sh` and its test, the `apply.yml` /
   `plan.yml` / `drift.yml` / `lock-providers.yml` changes, runbook entries (`dev-power`,
   `dev-power-failed`, `dev-down`), the build guide and CLAUDE.md. PR title: "Add the dev server
   (1 OCPU, 6 GB), stopped by default (no spend)".

No uat run is required: no server-level path changes (network, server and tunnel modules,
cloud-init are reused unchanged). If R1's or R3's fallback is needed, that module change gets its
own PR and uat run.
