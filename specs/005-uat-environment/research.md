# Research: Throwaway uat environment (spec 005)

Every decision below follows the spec and its two clarifications (2026-12-08): uat gets its own
NAT gateway, and the uat Cloudflare side is permanent and applied from `main`. Items marked
**verify** are confirmed at the first plan, apply or scope proof, each with a fallback.

## R1 — Where the permanent uat pieces live: `global`

**Decision**: `stacks/global/uat.tf` holds everything about uat that must outlive a run, all
through existing modules:

- `module "uat_access"` (`modules/access`, `env = "uat"`): the policies `uat-people` (owner's email)
  and `uat-ci` (a new service token `uat-ci`), the token's credentials in the **uat** vault as
  `pons-access-ci`, and the token-expiry alert;
- `module "uat_tunnel"` (`modules/tunnel`, `env = "uat"`, `role = "uat"`): the tunnel `uat-uat`, its
  one route `ssh-uat` → `ssh://localhost:22` (`people-and-ci`), the proxied CNAME, the Access
  application, and the token in the uat vault as `server-uat-tunnel-token`;
- `module "uat_alerts"` (`modules/alert-topic`): the topic `uat-alerts` in `ai/uat` with the owner's
  email subscription, confirmed once.

global already holds the everyday Cloudflare write token at apply and the read-only token at plan
and drift, so the weekly drift check covers these pieces with no new workflow.

**Rationale**: global is the stack for things shared and permanent, and the only one other stacks
may depend on. Keeping uat's permanent pieces out of prod keeps prod's state and credential free of
uat (constitution IV). A uat run then needs no Cloudflare credential at all (clarification Q2).

**Alternatives considered**:
- prod stack: puts a prod-owned writer into the uat compartment and mixes environments in one
  state; rejected.
- A new `uat-base` stack: one more state key, plan path and apply root for three module calls;
  rejected (XI).
- The uat stack itself: needs a Cloudflare credential in branch code; rejected by clarification Q2.
- Reusing prod's `prod-ci` token on `ssh-uat`: global cannot read prod's ids (IV), and a separate
  `uat-ci` token that opens only `ssh-uat` is the narrower credential (VII). The spec's assumption
  "pons needs no new credential" is superseded: pons gets read access to one more secret (R3).

## R2 — Everyday credentials reach into `ai/uat` for those pieces only

**Decision**: bootstrap adds to `terraform-ci` (everyday apply):

- `use vaults`, `use keys`, `manage secret-family` in `ai:uat` (write the two secrets; creating a secret needs `use vaults`, found on the first global apply);
- `manage ons-family` in `ai:uat` (the `uat-alerts` topic and its subscription).

`terraform-ci-plan` gets `read vaults`, `read keys`, `read secrets` and `read ons-family` in
`ai:uat`, so global's plan and drift can refresh them. Not `read secret-family`: that includes
secret bundles, and the plan credential is reachable from any same-repository branch (spec 001 R7).
(prod's plan credential has `read secret-family` in `ai:prod` through `everyday_families`; that
breadth predates this feature and is left to a separate decision.)

**Rationale**: the writer must hold both the Cloudflare token (to build the tunnel token) and the
uat vault; only the everyday pipeline has both. A higher-trust credential writing into a lower-trust
compartment opens no path from uat to prod.

**Alternatives considered**:
- Adding all everyday families for `ai:uat` (as for prod and dev): grants instance and network
  rights global never uses; rejected (VII).
- **verify**: whether `manage secret-family` accepts `where target.secret.name = …` on create.
  spec 001 V3 found the variable documented but not proven on create, so the rule is left
  unconditioned; the scope proof records it.

## R3 — The uat credential is narrowed from `all-resources` to what a run uses

**Decision**: bootstrap replaces `terraform-uat`'s `manage all-resources in compartment ai:uat` with:

- `manage virtual-network-family`, `instance-family`, `volume-family`, `bastion-family`, `alarms`
  in `ai:uat`;
- `read metrics`, `read instance-agent-plugins`, `inspect work-requests` in `ai:uat`;
- `read secrets` and `read ons-topics` in `ai:uat` (metadata only, to find the token secret's and
  topic's ids by name);
- `use ons-topics` in `ai:uat` (an alarm's destination); **verify** at the first create, fallback
  `use ons-family`;
- the existing state-bucket rules and `inspect compartments` / `read objectstorage-namespaces` in
  tenancy.

pons's rule gains `read secret-bundles in compartment ai:uat where target.secret.name =
'pons-access-ci'`. (Amended by spec 011: this right now belongs to `pons-uat-dev`; `pons` is production
only.)

**Rationale**: branch code runs with this credential. With `all-resources` it could read the uat CI
token and tunnel token, and delete the uat vault, key, secrets or topic that global owns. Without
`secret-bundles`, `vaults`, `keys` or `manage ons-family`, it can do none of that. This is the
constitution's least privilege (VII) applied to the one credential that runs unreviewed code.

**Residual risk (accepted)**: the uat server's own identity (spec 001) reads every secret in the uat
vault, so branch code on the server could read `pons-access-ci` (uat) and the uat tunnel token.
Each opens only `ssh-uat`, behind Access, on a host that branch already controls. Rotation:
runbook `access-token-rotate`, `tunnel-token-rotate`.

**Alternatives considered**: keep `all-resources` (simplest; rejected for the reasons above); a
separate vault for global-owned secrets in `ai/uat` (more pieces for no gain once the credential
cannot read secrets).

## R4 — Network: the prod module, unchanged, with uat's own NAT gateway

**Decision**: `module "network"` in `stacks/uat` with `env = "uat"`, `cidr = "10.20.0.0/16"`,
`subnets = { uat = { cidr = "10.20.1.0/24" } }`, `bastion_subnet_key = "uat"`,
`bastion_client_cidrs = ["192.0.2.1/32"]` (closed, as prod). The module brings its own NAT and
service gateways, the emptied default list, and the `internal`, `db-client` and `mysql` groups. The
server joins `internal` only; `db-client` and `mysql` stay empty in uat (nothing to reach).

**Prerequisite**: the tenancy's NAT gateway limit is 3 (service request, see the quickstart). Until
then the create fails at `oci_core_nat_gateway` with a limit error; `uat.yml` recognises it and
prints the runbook link (`uat-nat-limit`).

**Rationale**: FR-008 and constitution V: uat runs prod's network code, so a network change is
tested on uat.

## R5 — Server: the prod module, unchanged, from a one-entry `servers` map

**Decision**: `stacks/uat/servers.tf` holds `var.servers` with one entry `uat` (1 core, 6 GB, 50 GB,
subnet `uat`), validated: exactly one entry keyed `uat` (there is one tunnel), sizes as prod's
rules, and a cost cap of 1 core, 6 GB, 100 GB. `module "server"` gets `token_secret_id` and
`alarm_topic_id` from data sources that find `server-uat-tunnel-token` and `uat-alerts` by name
(postconditions: exactly one each). SSH keys come from `stacks/uat/keys/*.pub` (public keys only).

**Spec correction**: the module's minimum boot volume is 50 GB (OCI's minimum), so uat is 50 GB,
not 47; the spec's sizes and costs were corrected.

**Rationale**: FR-009; the map keeps the "servers list" rule (V) and the tags pons expects
(`role = uat`).

## R6 — Age: OCI's own creation time, not a value the branch writes

**Decision**: `scripts/uat-age.sh` decides from the `time-created` OCI records for the VCNs and
instances in `ai/uat`, oldest first:

- none → `nothing`;
- any older than 3 h, or any whose time cannot be parsed, or any dated in the future → `expired`;
- otherwise → `keep`.

Its decision function is pure and covered by `scripts/tests/uat-age.test.sh` (2 h 59 min keep,
3 h 01 min expired, missing, unparseable, future, empty).

The uat stack still records `created_at` (`time_static`) as a tag and output, for people and for the
handover summary.

**Rationale**: a branch can rewrite its own `created_at` output or tag; it cannot rewrite OCI's
`time-created`. Spec edge case "the branch removes the creation-time tag" is closed by design.

**Alternatives considered**: the `created_at` output alone (the guide's design; forgeable);
GitHub's run history (depends on run naming the branch controls).

## R7 — One uat at a time

**Decision**: create refuses, with no change, when either the uat state holds resources
(`terraform show -json`, never a `terraform state` subcommand) or `ai/uat` holds any VCN or instance.
It prints the existing uat's `branch`, `commit` and `created_at` outputs and the reaper deadline.
`uat.yml` and `uat-reaper.yml` share `concurrency: { group: uat, cancel-in-progress: false }`, and
every Terraform call uses `-lock-timeout=5m`.

**Rationale**: FR-002. The OCI check also catches orphans a failed destroy left outside state.

## R8 — Destroy runs the code that created the uat

**Decision**: destroy and the reaper read the `commit` output, check that commit out (fetch by SHA)
and run `terraform plan -destroy -out` then `terraform apply` of that saved plan. If the commit can
no longer be fetched, they fall back to `main` and say so. After the destroy, they list `ai/uat`
for VCNs and instances again; anything left is reported and fails the run (orphan).

**Rationale**: a branch may have changed providers or modules; destroying from `main` could fail on
a newer state schema. `terraform destroy` also plans orphaned addresses, so `main` is a safe
fallback when providers match.

## R9 — Workflows

**Decision**:

- `uat.yml`: `workflow_dispatch`, input `action: create | destroy`; the branch is GitHub's own
  "Use workflow from" selector. `run-name: uat <action> <ref> <sha7>`. Environment `uat`
  (deployment branches: all; no reviewer; holds the `terraform-uat` key and backend config only).
  Permissions `contents: read`, `statuses: write`. Create: R7 guard → init → plan → apply through
  `scripts/capacity-retry.sh run stacks/uat "<the plan's own counts>"` (AD offset retry, as prod) →
  handover summary (FR-004) → commit status `uat-tested = success` on the run's SHA (R10).
- `uat-reaper.yml`: `schedule: cron "17 * * * *"` plus `workflow_dispatch`; runs from `main`;
  environment `uat`; R6 decision → R8 destroy when `expired`.
- Failure notice (FR-005): a failed run fails visibly; GitHub emails the owner (the actor for
  `uat.yml`, the last editor of the cron for the reaper). The runbook says to keep "failed
  workflows" notifications on; a reaper that keeps failing is also caught by the tenancy budget.
- `plan.yml`: `scripts/changed-roots.sh` already finds `stacks/uat`; its plan job uses environment
  `uat` for that root (the only credential that can read the uat store). `apply.yml` and
  `drift.yml` never list `uat`.

**Recorded exception**: the PR plan of `uat` runs with `terraform-uat`, a write credential, while
every other PR plan is read-only (spec 001 FR-026). It is the same credential the uat button
already hands to branch code, confined to `ai/uat`, so no new reach is granted. Complexity Tracking.

## R10 — "Tested on uat" check

**Decision**: `checks.yml` gains a job `uat-required` (same-repository pull requests only). It runs
`scripts/server-level.sh <base> <head>`, which matches changed paths against
`scripts/server-level-paths.txt`:

- `modules/network/` (network, firewall);
- `modules/server/` (image lookup, boot step, alarms);
- `stacks/uat/`.

It sets the commit status `uat-tested` on the head SHA: `success` "not server-level" when nothing
matches, otherwise `failure` "needs uat create on <sha7>". A successful uat create sets `success`
"uat create <run url>" on its own SHA, which replaces the failure (latest status per context wins).

The pons half of the test (its playbook on uat) cannot be seen from terra; the PR template gains a
checkbox with the pons run link, and the proof records it.

**Rationale**: FR-014, SC-006. GitHub's free plan has no required checks on private repositories
(Active Exception), so a red status is the signal and merging on green is the owner's discipline,
as for `checks`.

**Accepted limit**: `uat.yml` from a branch could set the status without running. The owner is the
only person who presses the button; noted, not defended against.

## R11 — Tunnel module: a switch for the down alert

**Decision**: `modules/tunnel` gains `alert_on_down` (bool, default `true`), passed to the
notification policy's `enabled`. global sets `false` for the uat tunnel (FR-013).

**Rationale**: the uat tunnel is disconnected whenever no uat runs. `enabled` keeps the address
unchanged, so prod's plan is unchanged (no `moved` block needed); a disabled policy is visible in
code and in Cloudflare.

**Alternative**: `count` on the policy plus a `moved` block; rejected for the extra refactor.

## R12 — global's record guard accepts `ssh-uat`

**Decision**: `ssh-uat` is added to `records_owned_elsewhere` in `domain_appliedintelligent_com.tf`
with owner `global:uat_tunnel`. The guard already accepts only tunnel CNAMEs there.

**Rationale**: the CNAME is created by `module.uat_tunnel`, not by `module.dns`, so without this the
unmanaged-record guard fails every global plan.

## R13 — Handover summary (FR-004)

**Decision**: `stacks/uat/outputs.tf` gives `ssh_hostname` (`ssh-uat.appliedintelligent.com`, from
an input with that default, since uat reads no other state), `private_ips`, `instance_ids`, `tags`,
`compartment` (`ai/uat`, for pons's inventory), `access_secret_id` (`pons-access-ci` in the uat
vault, id only), `branch`, `commit` and `created_at`. `uat.yml` writes them as a table to the job
summary.

## R14 — Delivery order

1. **bootstrap** PR: R2 and R3 rights, pons's `ai:uat` secret; identity pipeline apply; scope proof
   updated (new uat cases: refused secret-bundles, vault delete, prod reads).
2. **global** PR: `uat.tf`, R11 tunnel switch, R12 guard; everyday apply.
3. **uat** PR: `stacks/uat`, `uat.yml`, `uat-reaper.yml`, `plan.yml` environment, `uat-required`
   check and scripts, runbook entries, constitution exception removed, build guide updated.
   It is proved by its own first runs (spec FR-017). Needs the NAT limit raised.

## Verify list

| Item | When | Fallback |
|---|---|---|
| `use ons-topics` suffices to create an alarm with that destination (R3) | first uat create | `use ons-family` in `ai:uat` |
| `read secrets` lets the data source list the token secret's metadata without contents (R3) | first uat plan | `inspect secrets` + name filter in a script |
| `terraform-uat` refused `read secret-bundles`, vault and key deletion (R3) | scope proof | tighten again; record |
| NAT limit raised to 3 (R4) | before first create | none: uat stays unavailable |
| A destroy fires no alarm (US6) | first destroy | add an alarm suppression before destroy |
