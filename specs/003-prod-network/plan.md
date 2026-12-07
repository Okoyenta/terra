# Implementation Plan: Prod Network — Reusable Private Network Module

**Branch**: `003-prod-network` | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/003-prod-network/spec.md`

## Summary

Add `modules/network` and a new `stacks/prod` root that calls it once for prod. The prod network
has the following:

- a private VCN 10.10.0.0/16 with app and data subnets (10.10.1.0/24 and 10.10.2.0/24), neither
  allowing public IPs;
- a NAT gateway and a service gateway, with one two-rule route table per subnet;
- the VCN's default security list taken over and emptied, and its default route table (empty) and
  DHCP options (unchanged) taken over so they are under drift watch;
- three NSGs: `internal` for free traffic between servers, `db-client` as a marker group, and
  `mysql`, which accepts 3306 only from `db-client`;
- a standard bastion with a placeholder allow-list, a 3-hour session limit and no sessions.

Safety is proved twice. Static trivy checks forbid internet gateways, internet ingress (now also in
security lists), subnets that allow public IPs, peering or DRG resources, and bastion sessions.
Plan-with-mock tests check rule values and reject every bad range.

CI changes:

- `drift.yml` plans `prod` too;
- `apply.yml` offers `prod`;
- `plan.yml` gains the constitution's `allow-destroy` guard for prod.

Cost: 0 USD. The spec's shared egress hub was found impossible: a NAT gateway serves only its own
VCN (research R1). The owner chose that prod owns the region's single NAT gateway, and uat and dev
egress is decided in their own briefs.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Rego for trivy
checks; Bash in workflows

**Primary Dependencies**: `oracle/oci ~> 9.15` (no Cloudflare in prod yet); tools as before:
tflint 0.17 ruleset, trivy with repo checks, terraform-docs, pre-commit

**Storage**: `oci` backend, bucket `terraform-state`, key `stacks/prod/terraform.tfstate`

**Testing**:
- `terraform test` with mock providers and `command = plan`, run by `scripts/run-tests.sh` behind
  the unroutable proxy, for `modules/network/tests` and `stacks/prod/tests`.
- Static trivy custom checks TERRA-OCI-002 to 007, with checks.yml proving each one fires on the
  bad fixture.
- Real read-back in `docs/proofs/0003-prod-network.md`.

**Target Platform**: OCI tenancy, home region (eu-frankfurt-1), compartment `ai/prod`;
GitHub-hosted runners

**Project Type**: Infrastructure-as-code repository (new module, new stack root, CI changes)

**Performance Goals**: prod plan under 5 minutes; drift detected within 7 days, or at once when run
by hand

**Constraints**:
- 0 USD; no inbound path from the internet; no peering.
- One NAT gateway per region (owner decision).
- No `terraform state`, `-lock=false` or `-target`; no hard-coded OCIDs; constitution I–XI.

**Scale/Scope**: 1 module, 1 stack root, 18 resources in prod, 3 new and 1 extended trivy checks,
3 workflow edits, 3 runbook entries

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: unchanged, PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | All network objects are in code, including the three cloud-created defaults (security list, route table, DHCP options), which are taken over by code and not edited by hand. `prod` joins the weekly drift check, as I requires. Bastion sessions are deliberately outside code (they are temporary, opened by hand during incidents), and are never drift. |
| 2 | A1, free limits, cost (II) | PASS | No compute. 0 USD (R10). |
| 3 | Zero public exposure (III) | PASS | No public IP or internet gateway; no inbound rule from the internet (the default list is emptied, and NSG sources are NSGs or the bastion `/32` inside the VCN); egress through NAT, Oracle services through the service gateway; bastion enabled with no sessions. Proved by static checks and tests. |
| 4 | Isolation (IV) | PASS | Prod's own VCN and compartment; no DRG, peering or LPG (TERRA-OCI-006). Nothing reads prod. The hub that would have needed an amendment is dropped (R1). |
| 5 | Modular (V) | PASS | Resources in `modules/network`; the stack only wires. Every input is typed, described and validated (CIDRs fully). uat and dev reuse the module unchanged. terraform-docs README. |
| 6 | Change safety (VI) | PASS with recorded exception | Plan on PR; apply through the owner-started count-checked pipeline; `allow-destroy` guard added for prod. uat test waived by the constitution's Active Exception "VI: uat test for server-level changes" (first prod network and server changes), which ends when the uat stack is merged. Rollback: revert and apply; nothing depends on the network yet. |
| 7 | Secrets, least privilege (VII) | PASS | No secrets. The existing `terraform-ci`/`terraform-ci-plan` scopes suffice, with no new rights (R8). |
| 8 | Boundaries (VIII) | PASS | Only rented network objects. |
| 9 | Portability (IX) | PASS | Standard networking; nothing app-facing. |
| 10 | Observable (X) | PASS | Tags `env`, `stack`, `managed_by` on everything. No alarm is required: X lists servers, buckets, databases and hostnames, and none is created. Runbook entries are added for break-glass, drift (prod) and allow-destroy. |
| 11 | Simplicity (XI) | PASS | Smallest network that meets the spec. No NAT toggle or hub for future environments. The problem solved is a home for prod servers and the database that the internet cannot enter. |

**Naming exception**: the bastion is named `prodbastion`, because Oracle allows letters and
digits only in bastion names (R5, confirmed). It is recorded in spec FR-018.

**Open item carried to the server brief**: whether a bastion session works with an empty default
security list. Oracle's docs are silent (R5). It is proved by T048 with the first server, with a
ready fallback: an outbound-only, inside-the-network rule.

## Project Structure

### Documentation (this feature)

```text
specs/003-prod-network/
├── spec.md
├── plan.md                    # this file
├── research.md                # R1–R11
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── network-module.md
│   └── prod-stack-and-ci.md
├── checklists/requirements.md
└── tasks.md                   # /speckit-tasks
```

### Source Code (repository root)

```text
modules/network/
├── main.tf          # vcn, default security list, gateways, route tables, subnets
├── nsg.tf           # 3 NSGs, rule map, rules
├── bastion.tf
├── variables.tf     # validated inputs (R6)
├── outputs.tf
├── versions.tf
├── README.md        # terraform-docs
└── tests/network.tftest.hcl

stacks/prod/
├── backend.tf  versions.tf  providers.tf  variables.tf  main.tf  outputs.tf
├── .terraform.lock.hcl
├── README.md
└── tests/prod.tftest.hcl

.trivy/checks/
├── no_internet_ingress.rego       # extended: security lists
├── subnet_no_public_ip.rego       # new TERRA-OCI-005
├── no_peering.rego                # new TERRA-OCI-006
└── no_bastion_session.rego        # new TERRA-OCI-007
.trivy/fixtures/public-exposure/main.tf   # one bad block per new check

.github/workflows/plan.yml         # allow-destroy guard
.github/workflows/apply.yml        # root choice + prod
.github/workflows/drift.yml        # matrix + prod
.github/workflows/checks.yml       # assert new check IDs fire on the fixture

docs/runbook.md                    # bastion-break-glass, allow-destroy, drift note
docs/proofs/0003-prod-network.md   # read-back (owner, after apply)
CLAUDE.md, build guide             # current state; network module row (no public subnet)
```

**Structure Decision**: one PR, one new stack (`prod`) plus its module and the CI it needs.
Constitution: one capability per PR. Nothing in `global` or `bootstrap` changes.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| VI: no uat run before merge | uat does not exist yet; prod runs nothing | Recorded in the constitution's Active Exceptions; ends when the uat stack and workflow merge |
| Region NAT limit leaves uat/dev egress open | Owner keeps the limit at 1 (R1) | A hub is impossible per Oracle docs; a NAT server breaks IV or costs compute. Revisit at brief 6 |
