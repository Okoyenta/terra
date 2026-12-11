# Proof: dev server (spec 010)

To be recorded by the owner after each apply (tasks T009, T013, T048 to T052). Applies run from
`main` through CI. Times are UTC. No secret value appears here.

## Part 1: bootstrap and global (PR 1, PR 2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | `apply.yml` root `bootstrap` (PR 1) | 0 added, 4 changed (dev-operator and pons policies, dev-operator user and group descriptions), 0 destroyed || Run 48753494177 (2026-12-11 09:23 UTC, #59 merged as `3cee6bc`): 0 added, 4 changed, 0 destroyed |
| 2 | `scope-proof.yml`, `dev-operator` row | list alarms in ai:dev allowed; list alarms in ai:prod, instances in ai:uat, secrets in ai:dev denied || Run 48753723164 (2026-12-11, `main` at `fc860ea`): all 13 dev-operator cases pass (alarms and instances in ai:dev allowed; ai:prod, ai:uat, state, dev vaults and secrets, every pons secret denied); all six identity jobs passed |
| 3 | `apply.yml` root `global` (PR 2; needs issue #56 settled first) | `records_owned_elsewhere` change only; no record added or removed by this PR || Run 48756465389 (2026-12-11, #60 merged as `5bbbcfe`; R2 enabled by the owner, issue #56 closed): 7 added (spec 008's R2 stores, not this PR), 0 changed, 0 destroyed; `drift.yml` run 48756650605 global and prod clean |
| 4 | Variable `DEV_COMPARTMENT_ID` on the `dev-operator` environment | OCID of `ai/dev` || Set 2026-12-11 to the `ai/dev` OCID (from the dev plan of #61) |

## Part 2: dev stack (PR 3; quickstart.md)

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | `apply.yml` root `dev` | counts as on the PR; step "Stop the new dev server after its first boot" waits for the tunnel, then stops dev || Run 48758305248 (2026-12-11, #61 merged as `c6d2421`): 38 added, 0 changed, 0 destroyed; tunnel healthy; the stop step failed (`dev-power.sh` not executable, fixed by #64) |
| 2 | OCI Console, `ai/dev` after the apply | `dev-dev` STOPPED; `dev-dev-down` has one active suppression ending about 89 days out || Stopped by `dev.yml` run 48811414490 after #65 (rights) and the first 89-day suppression; `dev.yml` run 48820045510 (after #66 to #68) reads it and reports "dev already stopped" |
| 3 | `dev` workflow, action `start` | ends RUNNING within 15 minutes; summary lists the code and ssh-dev hostnames || Run 48822599798 (2026-12-11): RUNNING; down alarm re-armed after the 10-minute grace |
| 4 | `https://code.appliedintelligent.com` and `https://vscode.appliedintelligent.com` in a private window | Cloudflare login first; then T3 Code, and VS Code (code-server) (ports confirmed with pons, T002; docs/pons/dev-role.md) | |
| 5 | `cloudflared access ssh --hostname ssh-dev.appliedintelligent.com` | login, then a shell on `dev-dev` | |
| 6 | From dev: `nc -zv -w5 10.10.2.20 3306`, `nc -zv -w5 10.10.1.<app> 22`, `nc -zv -w5 10.10.1.<workers> 5432` | all time out (SC-002) | |
| 7 | `dev` workflow, action `stop` | ends STOPPED; no `dev-dev-down` email in the following 30 minutes (SC-004) || Run 48825087874 (2026-12-11): "dev stopped"; no-down-email check over 30 minutes: owner |
| 8 | Leave dev running past 22:00 UTC | stopped by the scheduled run; no down email | |
| 9 | Next `drift.yml` with dev running, and again with dev stopped | Stopped: run 48820315172; running: run 48824863600; global, prod and dev clean both times |
| 10 | `scope-proof.yml` `dev-operator`: start/stop on a prod instance | denied | |
| 11 | Invoice for the month dev was used | 0 USD for dev compute within the 4-core/24 GB allowance (Q2) | |

## Research items to verify on the first real runs

| Item | Check | Actual |
|---|---|---|
| R1 | Proved: dev plan clean while stopped (run 48820315172) and running (run 48824863600) |
| R3 a | `dev-operator` can create and delete an alarm suppression with `manage alarms` minus create/delete/move (first `dev` stop) || Refused with create/delete excluded (run 48760533202); works with `manage alarms` except move plus `read metrics` (#65, bootstrap run 48762308591; `dev.yml` run 48811414490) |
| R3 b | The OCI CLI accepts `--level ALARM` on `alarm-suppression create` || Accepted (run 48811414490). Also found: one alarm-wide suppression per alarm, no update (run 48811916543, fixed by #66); the list is `alarm-suppression-collection list-alarm-suppressions` (#68) |
| R3 c | A suppression does not show as a change on the alarm in a dev plan || No change on the alarm in the dev plan with the suppression present (run 48820315172) |
| R5 | T3 Code's port (3773 assumed) and code-server's (8080) match pons's `dev` role (T002) | |
