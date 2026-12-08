# Implementation Plan: First Prod Servers — app and workers behind Cloudflare

**Branch**: `004-prod-servers` | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/004-prod-servers/spec.md`

## Summary

Four new modules and one changed module:

- **`modules/server`** (reused unchanged by uat and dev): one A1 instance with Ubuntu 24.04 aarch64
  (found by lookup), no public IP, legacy IMDS off, and its three alarms (down, CPU, memory). Its
  first-boot script does one job: read the server's tunnel token from the prod vault with its
  instance identity, write it to a root-only file, then install and start `cloudflared`.
- **`modules/tunnel`**: one Cloudflare tunnel per server. Its token is built locally from a
  Terraform-held secret and written only to the vault. The module also creates the ingress
  routes, the proxied CNAMEs, an Access application per non-public hostname and a
  tunnel-down notification.
- **`modules/access`**: reusable people and CI policies, the CI service token (secret to the vault
  as `pons-access-ci`), and an expiry alert.
- **`modules/uptime-monitor`**: Better Stack monitors, created paused.
- **`modules/dns`** (changed): learns which hostnames another stack owns.

`stacks/prod` gains `var.servers`, the only place servers are added, removed or resized. Its
validation refuses totals above 2 cores, 12 GB or 200 GB. Everything per server is derived from
the list.

Delivery takes three PRs in a forced order (research R14):

1. bootstrap: Cloudflare read and write rights, and `pons-access-ci`;
2. global: drop the unused apex A record, and accept prod-owned tunnel hostnames;
3. prod: everything else, plus the CI changes (Better Stack token, capacity-retry loop in
   `apply.yml`, trivy check TERRA-OCI-008).

Cost: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash (boot
script, workflows, retry script); a short Python snippet run once at first boot; Rego for trivy

**Primary Dependencies**:
- Providers:
  - `oracle/oci ~> 9.15`;
  - `cloudflare/cloudflare ~> 5.30` (v5 resource names: `cloudflare_zero_trust_tunnel_cloudflared*`,
    `cloudflare_zero_trust_access_*`, `cloudflare_notification_policy`, `cloudflare_dns_record`);
  - `hashicorp/random ~> 3.7`;
  - `BetterStackHQ/better-uptime` (minor pin at implementation).
- Server-side: Cloudflare's apt repository for `cloudflared`, and the `oci` Python SDK in a venv
  that is deleted after the boot step.

**Storage**: `oci` backend, key `stacks/prod/terraform.tfstate`. prod reads global's state
(`zone_ids`) through `terraform_remote_state`. Secrets go to `prod-vault`: `server-app-tunnel-token`,
`server-workers-tunnel-token` and `pons-access-ci`.

**Testing**:
- `terraform test`, plan only with mocks, through `scripts/run-tests.sh`, for `modules/server`,
  `modules/tunnel`, `modules/access`, `modules/uptime-monitor`, `modules/dns`, `stacks/prod`,
  `stacks/global` and `bootstrap`.
- A bash table test for the retry classifier.
- trivy custom checks, with TERRA-OCI-008 new.
- Real proofs in `docs/proofs/0004-prod-servers.md`.

**Target Platform**: OCI eu-frankfurt-1 (3 ADs), compartment `ai/prod`; Cloudflare account and
zone appliedintelligent.com; Better Stack free team; GitHub-hosted runners

**Project Type**: Infrastructure-as-code repository (four new modules, one changed module,
changes to three roots, CI)

**Performance Goals**:
- Tunnel connected within 10 minutes of instance creation.
- SSH through Access in under 1 minute after login (SC-004).
- Alerts within 10 minutes (SC-006).
- Prod plan under 5 minutes.

**Constraints**:
- 0 USD; 2 cores, 12 GB, 147/200 GB.
- No public IP; no inbound internet rule.
- No credential in boot data, plans or logs.
- Plan and drift credentials stay read-only, with the one recorded Better Stack exception.
- No `-target`, `-lock=false` or `terraform state`; no hard-coded OCIDs.

**Scale/Scope**:
- Prod: about 35 resources added (data-model.md Counts), 8 outputs, 6 server alarms, 3 Cloudflare
  notifications, 2 monitors.
- 8 new and 2 extended runbook entries.
- 3 PRs.

There are no open NEEDS CLARIFICATION items. Provider details still to be confirmed at the first
plan or apply are marked **verify** in research.md (R4, R10, R11, R12, R13), each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with the
exceptions recorded below.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Every server, tunnel, record, Access object, alarm, notification and monitor is in code. The apex record is removed by code, not by hand. Prod hostnames are recognised by global's guard only by name, type and target shape (R6). After first boot, keys and boot data belong to pons and are ignored (R9), so a pons change is not drift. Owner proof steps (a test page, a stopped tunnel or server) are recorded and reverted, and are never left as state. |
| 2 | A1, free limits, cost (II) | PASS | `VM.Standard.A1.Flex` only. A `validation` (not a `check`) refuses totals above `free_ocpus` 2, `free_memory_gb` 12 and `free_storage_gb` 200 (R1). Totals: 2 cores, 12 GB, 147 GB. Tunnels, Access (1 user), alarms, notifications, vault secrets and 2 of 10 Better Stack monitors are free: **0 USD**. |
| 3 | Zero public exposure (III) | PASS | `assign_public_ip = false`, legacy IMDS off, no NSG or security-list change (spec 003 rules hold). Ingress only through tunnels. Access is in front of `ssh-app`, `ssh-workers` and `grafana`. Only the two site names are public, by spec. Route services are validated to be `localhost` only. Bastion unchanged. Proved by tests and by TERRA-OCI-008. |
| 4 | Isolation (IV) | PASS | prod reads global (the allowed direction); global does not read prod (R6). uat and dev server rules name only their own compartments (FR-010, unchanged). No new network path. |
| 5 | Modular (V) | PASS | Resources live in `modules/server`, `tunnel`, `access` and `uptime-monitor`; the stack only wires. Every input is typed, described and validated (sizes, routes, keys). terraform-docs READMEs. `servers` is the single place to change servers (SC-009, tested). uat and dev will reuse `server` and `tunnel` unchanged. |
| 6 | Change safety (VI) | PASS with recorded exception | Plans on each PR. Applies through the count-checked `apply.yml`; the capacity retry can only complete the reviewed change, never widen it (R7). `ignore_changes` covers image, user_data, ssh keys and AD. Nothing is destroyed in prod; the one destroy is the unused apex A record in global, which is stated in its PR, with rollback by re-adding it. The uat test is waived by the Active Exception "VI: uat test for server-level changes" (first prod server changes). Rollback for prod: revert the PR with `allow-destroy`; no data lives on the servers yet. |
| 7 | Secrets, least privilege (VII) | PASS with recorded exception | Tunnel tokens and the CI service token live only in the prod vault and in state. Boot data holds a secret OCID, not a secret. Servers read with their instance identity (spec 001 rule). The plan token gains read-only Cloudflare groups that reveal no credential (R4, R13). **Exception**: Better Stack offers no documented read-only Uptime token, so the plan environment holds a write token confined to the monitoring team (R12, Complexity Tracking). |
| 8 | Boundaries (VIII) | PASS | Boot does only the vault read and the `cloudflared` install and start; the helper venv is deleted (R5). No users, packages or app config beyond that. Handover is by tags, outputs (ids only) and vault secrets. |
| 9 | Portability (IX) | PASS | SSH, HTTP, standard Ubuntu. Cloudflare Tunnel and Access are infrastructure-level and already fixed by the constitution; apps are unaware of them. |
| 10 | Observable (X) | PASS | Each server has down, CPU and memory alarms; each tunnel a down alert; each public hostname a Better Stack monitor (created paused, by the clarified FR-022); the CI token an expiry alert. Each carries a severity and runbook entry, and eight runbook entries are added and two extended. OCI resources carry the four tags. Cloudflare and Better Stack objects have no freeform tags on these plans, so they carry them by convention, recorded below: the name starts with `<env>-<role>` (or `<env>-` for shared objects); DNS records have `comment = "managed_by=terra env=prod stack=prod role=<role>"`; Access apps, policies and notification policies have the same string in their name or description; Better Stack monitors have it in their name. Tests assert this convention (T070). |
| 11 | Simplicity (XI) | PASS | Two servers, one tunnel each, no load balancer. Alarms sit in the server module rather than a separate monitoring module, so they cannot be forgotten. The problem solved is running the business's servers for free, with no exposure and no silent failure. |

**Guide deviations, following the constitution**:
- cloud-init reads the token from the vault; the guide passed it in and output it for pons.
- The server module has no `public_ip` output.
- Alarms live with the server; the guide had a `monitoring` module.
- The capacity retry moves AD through a variable that is ignored after creation.

The build guide is updated in PR 3.

## Project Structure

### Documentation (this feature)

```text
specs/004-prod-servers/
├── spec.md
├── plan.md                         # this file
├── research.md                     # R1–R15
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── modules.md                  # server, tunnel, access, uptime-monitor, dns change
│   ├── prod-stack-and-ci.md        # stacks/prod, workflows, runbook, proof
│   └── bootstrap-and-global.md     # PR 1 and PR 2
├── checklists/requirements.md
└── tasks.md                        # /speckit-tasks
```

### Source Code (repository root)

```text
modules/server/                     # new
├── main.tf  alarms.tf  cloud-init.sh.tftpl  variables.tf  outputs.tf  versions.tf  README.md
└── tests/server.tftest.hcl
modules/tunnel/                     # new
├── main.tf  access.tf  variables.tf  outputs.tf  versions.tf  README.md
└── tests/tunnel.tftest.hcl
modules/access/                     # new
├── main.tf  variables.tf  outputs.tf  versions.tf  README.md
└── tests/access.tftest.hcl
modules/uptime-monitor/             # new
├── main.tf  variables.tf  outputs.tf  versions.tf  README.md
└── tests/uptime_monitor.tftest.hcl
modules/dns/                        # changed: records_owned_elsewhere
├── main.tf  variables.tf  README.md  tests/dns.tftest.hcl

bootstrap/                          # PR 1
├── variables.tf  cloudflare.tf  tests/invariants.tftest.hcl

stacks/global/                      # PR 2
├── domain_appliedintelligent_com.tf  domains.tf  tests/global.tftest.hcl  README.md

stacks/prod/                        # PR 3
├── servers.tf (new)  main.tf  variables.tf  outputs.tf  providers.tf  versions.tf
├── keys/owner.pub  keys/pons-ci.pub
├── .terraform.lock.hcl  README.md
└── tests/prod.tftest.hcl

scripts/capacity-retry.sh           # new (R7)
scripts/tests/capacity-retry.test.sh
scripts/run-tests.sh                # BETTERUPTIME_ leak guard
.trivy/checks/instance_hardening.rego          # TERRA-OCI-008
.trivy/fixtures/public-exposure/main.tf
.github/workflows/apply.yml  plan.yml  drift.yml  checks.yml

docs/runbook.md                     # server-down, server-cpu, server-memory, tunnel-down,
                                    # tunnel-token-rotate, access-token-rotate, site-down,
                                    # capacity-retry; drift / unmanaged-dns notes
docs/proofs/0004-prod-servers.md    # owner, after apply
specs/001-…/contracts/vault-secrets.md
CLAUDE.md, build guide              # current state; server, tunnel and handover sections
```

**Structure Decision**: three PRs, one root each, in the order bootstrap → global → prod
(research R14). The modules ship with the PR of the root that first uses them: `dns` with global,
and the four new modules with prod.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| VI: no uat run before merge | uat does not exist yet | Recorded in the constitution's Active Exceptions; it ends when the uat stack and workflow merge |
| VII / spec 001 FR-026: the plan environment holds a write credential (Better Stack) | Better Stack documents no read-only Uptime token the provider accepts (R12); the drift check must refresh the monitors | Leaving monitors out of plan and drift breaks I. A separate unscheduled root breaks X (alerting with the resource). The blast radius is a free monitoring team with no data or billing. **Ends when** a read-only Uptime token works for refresh (tested first, in a task). |
| Every prod server can read every prod secret | Spec 001 chose one dynamic group per environment (V3) | One group per server needs a bootstrap change per server and breaks SC-009 (servers list only). VII forbids only cross-environment reads. |
| X: tags on Cloudflare and Better Stack objects are a name or comment convention | These objects have no freeform tags on the free plans (DNS record tags are a paid feature) | Leaving them unmarked breaks the handover and makes hand-made objects hard to spot. A paid plan costs money (II). **Ends when** a provider offers tags on the object, or a constitution PATCH amendment adopts the convention. |
| A destroy in global (apex A record) | The apex must be free for the tunnel CNAME (Cloudflare forbids both) | Keeping the A record blocks FR-013. The record is unused (spec US5); rollback is re-adding it. |
