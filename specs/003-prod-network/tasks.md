---

description: "Task list for the prod network: reusable private network module, prod stack, drift"
---

# Tasks: Prod Network — Reusable Private Network Module

**Input**: Design documents from `specs/003-prod-network/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Included. The spec asks for them (US5, FR-013, FR-014), and the constitution requires
plan-and-mock tests for every module. In each story the test tasks come first, and they must fail
before their implementation exists. Static guarantees ("no resource of type X") are trivy custom
checks (research R7); value guarantees are `terraform test` runs.

**Organization**: grouped by user story. **Delivery is one PR** (plan.md Structure Decision). Every
story's code lands in that PR; the owner applies it once and then proves each story.

**Agent rule**: tasks marked **(owner)** apply, touch the console or open bastion sessions, and are
done by the owner only, through `apply.yml` on `main` with the reviewed counts. Agents run `plan`,
tests and checks. They never apply, and never read `*.tfvars`, state or keys (CLAUDE.md,
constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US6 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: empty module and stack roots that `init` and `validate` accept

- [X] T001 [P] Create `modules/network/versions.tf` (`oracle/oci ~> 9.15`, no provider block) and empty `main.tf`, `nsg.tf`, `bastion.tf`, `variables.tf`, `outputs.tf`, following `modules/budget` for layout and the header comment style
- [X] T002 [P] Create `stacks/prod/backend.tf` (key `stacks/prod/terraform.tfstate`), `stacks/prod/versions.tf` (`required_version = "~> 1.15.0"`, `oracle/oci ~> 9.15`), `stacks/prod/providers.tf` (oci provider as in `stacks/global/providers.tf`), and `stacks/prod/variables.tf` (`tenancy_ocid`, `region`, `oci_profile`, copying global's types, descriptions and validations), per contracts/prod-stack-and-ci.md
- [X] T003 Generate `stacks/prod/.terraform.lock.hcl` with `terraform -chdir=stacks/prod init -backend=false` then `terraform -chdir=stacks/prod providers lock -platform=linux_arm64 -platform=linux_amd64` (depends on T002)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: validated module inputs, the stack wiring, the test harness and the pipeline pieces
every story needs.

**⚠️ CRITICAL**: no story work starts until this phase is complete

- [X] T004 Write the module inputs in `modules/network/variables.tf` with type, description and validation for `env`, `compartment_id`, `cidr`, `subnets`, `bastion_subnet_key`, `bastion_client_cidrs` and `tags`, as data-model.md "Module inputs" and contracts/network-module.md Inputs specify (Network.cidr, Network.dns_label, Subnet.cidr, Subnet.dns_label, Bastion.client_cidr_block_allow_list, Bastion.target subnet). Use the IPv4-to-integer locals of research R6 for the private-range, inside-network and no-overlap rules (cross-variable validation, Terraform ≥ 1.9). Each error message names its input.
- [X] T005 Add `locals` in `modules/network/main.tf`: `tags` (input tags merged; the Network, Subnet and NSG name patterns of data-model.md), and `nsg_rules`, a map keyed `internal-self`, `internal-ssh-bastion`, `internal-egress`, `mysql-from-db-client`, used later by `nsg.tf` (data-model.md "Network security group")
- [X] T006 Write `stacks/prod/main.tf`: `data.oci_identity_compartments` lookup of `ai` under `var.tenancy_ocid` then `prod` under `ai` (research R8), and `module "network"` with the prod values of contracts/prod-stack-and-ci.md (`env = "prod"`, `cidr = "10.10.0.0/16"`, subnets `app` 10.10.1.0/24 and `data` 10.10.2.0/24, `bastion_client_cidrs = ["192.0.2.1/32"]`, tags `{ env = "prod", stack = "prod", managed_by = "terra" }`)
- [X] T007 Write `modules/network/outputs.tf` and `stacks/prod/outputs.tf` with every output of contracts/network-module.md Outputs (stack outputs re-export the module's). Outputs whose resources do not exist yet are added in the story that creates them, so `validate` stays green.
- [X] T008 [P] Create the test harness `modules/network/tests/network.tftest.hcl`: `mock_provider "oci" {}`, default `variables` (env `test`, a mock compartment OCID, `10.10.0.0/16`, two subnets, placeholder bastion list, tags), and `override_data` for `data.oci_core_services` returning one service named `All FRA Services In Oracle Services Network` with a `cidr_block` label
- [X] T009 [P] Create the test harness `stacks/prod/tests/prod.tftest.hcl`: `mock_provider "oci" {}`, variables as in `stacks/global/tests/global.tftest.hcl` (tenancy, region), and `override_data` for both compartment lookups and for `module.network.data.oci_core_services.this`
- [X] T010 [P] Add `prod` to the `root` choice in `.github/workflows/apply.yml` (`options: [bootstrap, global, prod]`), and update the header comment
- [X] T011 [P] Add the `allow-destroy` guard to `.github/workflows/plan.yml` (contracts/prod-stack-and-ci.md, research R9):
  - add `labeled` and `unlabeled` to the `pull_request` triggers if they are missing;
  - after the comment step, for `matrix.root == 'prod'` only: fail when `$RUNNER_TEMP/plan.txt` has a line matching `will be destroyed` or `must be replaced` and `contains(github.event.pull_request.labels.*.name, 'allow-destroy')` is false;
  - print the addresses in the failure.
- [X] T012 [P] Add the runbook entry `allow-destroy` to `docs/runbook.md`: what the guard means, and that the label is added only when the PR states why and the rollback path (constitution VI)

**Checkpoint**: `terraform -chdir=modules/network validate` and `terraform -chdir=stacks/prod validate` pass (after `init -backend=false`)

---

## Phase 3: User Story 1 - Prod has a private network that nothing on the internet can enter (Priority: P1) 🎯 MVP

**Goal**: VCN, two private subnets, NAT and service gateways, two-rule route tables; no internet
gateway and no peering.

**Independent Test**: The plan adds only network resources. After the apply, the read-back shows no
internet gateway, subnets that prohibit public IP, and routes only to NAT and SGW (quickstart §5).

### Tests for User Story 1 ⚠️ (write first, must fail)

- [X] T013 [P] [US1] Add runs `private_by_default` (every `oci_core_subnet.this` has `prohibit_public_ip_on_vnic` and `prohibit_internet_ingress` true; no availability domain) and `routes_only_to_nat_and_sgw` (each `oci_core_route_table.this` has exactly 2 `route_rules`: `0.0.0.0/0` `CIDR_BLOCK` → NAT id, services label `SERVICE_CIDR_BLOCK` → SGW id) to `modules/network/tests/network.tftest.hcl`
- [X] T014 [P] [US1] Add a run `prod_ranges_and_names` to `stacks/prod/tests/prod.tftest.hcl` asserting `module.network` VCN cidr `10.10.0.0/16`, subnet cidrs `10.10.1.0/24` / `10.10.2.0/24`, names `prod-vcn`, `prod-app`, `prod-data`, and tags `env`, `stack`, `managed_by`
- [X] T015 [P] [US1] Add trivy check `.trivy/checks/subnet_no_public_ip.rego` (TERRA-OCI-005: `oci_core_subnet` must set `prohibit_public_ip_on_vnic = true`) and `.trivy/checks/no_peering.rego` (TERRA-OCI-006: no `oci_core_drg`, `oci_core_drg_attachment`, `oci_core_local_peering_gateway`, `oci_core_remote_peering_connection`), in the style of `.trivy/checks/no_internet_gateway.rego`
- [X] T016 [P] [US1] Add one bad block per new check to `.trivy/fixtures/public-exposure/main.tf` (a subnet without the flag, a DRG, an LPG), and extend the fixture assertion step in `.github/workflows/checks.yml` so it requires TERRA-OCI-005 and TERRA-OCI-006 to fire

### Implementation for User Story 1

- [X] T017 [US1] In `modules/network/main.tf` add:
  - `oci_core_vcn.this` (data-model.md Network.name, Network.cidr, Network.dns_label);
  - `data.oci_core_services.this` filtered on `All .* Services In Oracle Services Network`;
  - `oci_core_nat_gateway.this` and `oci_core_service_gateway.this` (data-model.md Gateways), all with `freeform_tags = local.tags`.
- [X] T018 [US1] In `modules/network/main.tf` add `oci_core_route_table.this` (`for_each = var.subnets`, data-model.md "Route table" rules, name `<env>-rt-<key>`) and `oci_core_subnet.this` (`for_each = var.subnets`, data-model.md Subnet.name, Subnet.cidr, Subnet.dns_label, Subnet.prohibit_public_ip_on_vnic, Subnet.prohibit_internet_ingress, Subnet.route_table, Subnet.availability domain); `security_list_ids` is wired in US2 (depends on T017)
- [X] T019 [US1] Add the `vcn_id`, `vcn_cidr`, `subnet_ids`, `nat_gateway_id` and `service_gateway_id` outputs in `modules/network/outputs.tf` and `stacks/prod/outputs.tf` (contracts/network-module.md)

**Checkpoint**: T013–T016 pass; `trivy config` on the repo is clean, and on the fixture it fires
005 and 006

---

## Phase 4: User Story 2 - The cloud's open-SSH default is taken over and emptied (Priority: P1)

**Goal**: the default security list is managed with zero rules from the first apply.

**Independent Test**: The read-back shows a default list with `[]` ingress and egress. A rule added
by hand appears as a removal in the next plan and drift check.

### Tests for User Story 2 ⚠️

- [X] T020 [P] [US2] Add runs to `modules/network/tests/network.tftest.hcl`:
  - `default_security_list_empty`: no `ingress_security_rules` and no `egress_security_rules` on `oci_core_default_security_list.this`, and every subnet's `security_list_ids` is exactly `[that list]`;
  - `default_route_table_empty`: no `route_rules` on `oci_core_default_route_table.this`, and no subnet uses it;
  - `default_dhcp_vcn_resolver`: `oci_core_default_dhcp_options.this` has `DomainNameServer` `VcnLocalPlusInternet` and `SearchDomain` `<env>.oraclevcn.com`.
- [X] T021 [P] [US2] (Changed in implementation: trivy's raw input has no nested blocks, so security-list rules are proved by T020's tests, not trivy; see research R7. Original task:) Extend `.trivy/checks/no_internet_ingress.rego` (TERRA-OCI-004) to also deny `ingress_security_rules` blocks with `source` `0.0.0.0/0` or `::/0` in `oci_core_security_list` and `oci_core_default_security_list`; add such a block to `.trivy/fixtures/public-exposure/main.tf`

### Implementation for User Story 2

- [X] T022 [US2] Add the takeovers of the three cloud-created defaults to `modules/network/main.tf` (research R2, R3):
  - `oci_core_default_security_list.this`: `manage_default_resource_id = oci_core_vcn.this.default_security_list_id`, no rule blocks, name per data-model.md "Default security list" name;
  - `oci_core_default_route_table.this`: data-model.md "Default route table" name, manages, route rules;
  - `oci_core_default_dhcp_options.this`: data-model.md "Default DHCP options" name, DomainNameServer, SearchDomain.
  All carry `freeform_tags = local.tags`.
- [X] T023 [US2] Set `security_list_ids = [oci_core_default_security_list.this.id]` on `oci_core_subnet.this` in `modules/network/main.tf` (data-model.md Subnet.security_list_ids)

**Checkpoint**: T020–T021 pass

---

## Phase 5: User Story 3 - Servers talk freely to each other; the database only to app and workers (Priority: P1)

**Goal**: the NSGs `internal`, `db-client` and `mysql` with exactly the rules in data-model.md.

**Independent Test**: The NSG rules read back as data-model.md; tests prove no source outside the
network and that `mysql` admits only `db-client` on 3306.

### Tests for User Story 3 ⚠️

- [X] T024 [P] [US3] Add to `modules/network/tests/network.tftest.hcl`:
  - run `no_inbound_from_outside`: every `oci_core_network_security_group_security_rule.this` with direction `INGRESS` has `source_type = "NETWORK_SECURITY_GROUP"` with a source that is one of this module's NSG ids, or a `CIDR_BLOCK` `/32` inside `var.cidr`; none is `0.0.0.0/0` or `::/0`;
  - run `mysql_only_from_db_client`: exactly one ingress rule on the `mysql` NSG, protocol `6`, port 3306–3306, source the `db-client` NSG;
  - run `internal_talks_freely`: `internal-self` is protocol `all` from `internal`, and `internal-egress` is protocol `all` to `0.0.0.0/0`.

### Implementation for User Story 3

- [X] T025 [US3] In `modules/network/nsg.tf` add `oci_core_network_security_group.this` for `internal`, `db-client` and `mysql` (names `<env>-nsg-<key>`), and `oci_core_network_security_group_security_rule.this` over `local.nsg_rules` for `internal-self`, `internal-egress` and `mysql-from-db-client` (data-model.md "Network security group" rules; all stateful)
- [X] T026 [US3] Add the `nsg_ids` output (map key → id) to `modules/network/outputs.tf` and `stacks/prod/outputs.tf`

**Checkpoint**: T024 passes

---

## Phase 6: User Story 5 - Tests prove the network's safety rules without touching the cloud (Priority: P1)

**Goal**: every invalid range fails the plan, and CI runs it all on every PR.

**Independent Test**: `scripts/run-tests.sh` passes. The scratch-branch changes of quickstart §2
each fail a check.

### Tests for User Story 5 ⚠️

- [X] T027 [P] [US5] Add the `rejects_*` runs (`command = plan`, `expect_failures`) to `modules/network/tests/network.tftest.hcl`, one per case:
  - `cidr`: malformed `10.10.0/16`; non-canonical `10.10.1.5/16`; public `8.8.0.0/16`; `/8` and `/28` prefixes;
  - `subnets`: subnet outside the network; two overlapping subnets; `/20` and `/29` subnets; key `App-1`; empty map;
  - `bastion_client_cidrs`: `0.0.0.0/0`; `10.0.0.0/16`; `[]`;
  - `bastion_subnet_key = "nope"`.
  Add `accepts_valid_ranges` with uat-like (`10.20.0.0/16`, one subnet `10.20.1.0/24`) and dev-like values, so valid uat and dev inputs pass (SC-004, SC-007).

### Implementation for User Story 5

- [X] T028 [US5] Fix any validation in `modules/network/variables.tf` that T027 shows is missing or too loose, until every case fails with a message naming its input
- [X] T029 [US5] Run `scripts/run-tests.sh` and `pre-commit run --all-files` and confirm both suites (`modules/network`, `stacks/prod`) are picked up and pass; no change to `scripts/run-tests.sh` is expected (it scans `stacks/*/tests` and `modules/*/tests`)

**Checkpoint**: all tests pass; checks.yml asserts every TERRA-OCI check fires on the fixture

---

## Phase 7: User Story 4 - Break-glass access exists but is never open (Priority: P2)

**Goal**: one closed bastion, SSH reachable only from it, and no sessions in code.

**Independent Test**: The read-back shows the placeholder allow-list, a TTL of 10800 and `[]`
sessions; trivy forbids session resources.

### Tests for User Story 4 ⚠️

- [X] T030 [P] [US4] Add run `bastion_closed` to `modules/network/tests/network.tftest.hcl` (type `standard`, `max_session_ttl_in_seconds = 10800`, target subnet = `app` subnet, allow-list equals input and has no `/0`), and extend `no_inbound_from_outside` expectations with the `internal-ssh-bastion` rule (TCP 22, `CIDR_BLOCK` `<bastion private IP>/32`). Override `private_endpoint_ip_address` in the test (for example `10.10.1.10`)
- [X] T031 [P] [US4] Add trivy check `.trivy/checks/no_bastion_session.rego` (TERRA-OCI-007: no `oci_bastion_session`), with a bad block in `.trivy/fixtures/public-exposure/main.tf` and the check ID required in the `.github/workflows/checks.yml` fixture step
- [X] T032 [P] [US4] Add a run `prod_bastion_placeholder` to `stacks/prod/tests/prod.tftest.hcl` asserting the prod allow-list is exactly `["192.0.2.1/32"]`

### Implementation for User Story 4

- [X] T033 [US4] In `modules/network/bastion.tf` add `oci_bastion_bastion.this` with the values in data-model.md Bastion.name, Bastion.type, Bastion.target subnet, Bastion.client_cidr_block_allow_list and Bastion.max_session_ttl_in_seconds. The name is `<env>bastion`, confirmed by Oracle's docs (research R5).
- [X] T034 [US4] Add the `internal-ssh-bastion` entry to `local.nsg_rules` in `modules/network/main.tf` (TCP 22 from `"${oci_bastion_bastion.this.private_endpoint_ip_address}/32"`, FR-012), and the `bastion_id` output to `modules/network/outputs.tf` and `stacks/prod/outputs.tf`
- [X] T035 [P] [US4] Add runbook entry `bastion-break-glass` to `docs/runbook.md`, following contracts/prod-stack-and-ci.md:
  1. Open a PR that sets `bastion_client_cidrs` to your `/32` in `stacks/prod/main.tf`, then plan and apply.
  2. Create a port-forwarding session of at most 3 h (console or `oci bastion session create-port-forwarding`); it needs no agent plugin on the server.
  3. Do the work.
  4. Open a revert PR and apply it.
  5. Record the session on the incident.
  Note that sessions are never drift.

**Checkpoint**: T030–T032 pass

---

## Phase 8: User Story 6 - Changes made to prod outside code are caught within a week (Priority: P2)

**Goal**: the drift check plans `prod` as well as `global`.

**Independent Test**: A manual `drift.yml` run passes for both roots. A hand-added NSG rule fails the
prod leg and updates the single `drift` issue (quickstart §6).

- [X] T036 [US6] Set `matrix.root: [global, prod]` in `.github/workflows/drift.yml` and remove the "prod is added by the brief…" comment; confirm the job's env passes `TF_VAR_tenancy_ocid`, `TF_VAR_region` and `TF_VAR_oci_profile` (extra Cloudflare vars are ignored by prod)
- [X] T037 [P] [US6] Update the `drift` entry in `docs/runbook.md`: it covers `prod`, and bastion sessions are not drift

---

## Phase 9: Polish, PR and proofs

- [X] T038 [P] Generate `modules/network/README.md` and `stacks/prod/README.md` with terraform-docs (`pre-commit run terraform_docs --all-files`)
- [X] T039 [P] Update `CLAUDE.md` "Current state" (spec 003: `modules/network`, `stacks/prod` network, drift covers prod, allow-destroy guard; uat/dev egress open, research R1)
- [X] T040 [P] Update the build guide `terra Infrastructure Repository Build Guide.md`:
  - "network" module row: inputs and outputs per contracts/network-module.md, no `public_subnet_id` or `ssh_allowed_cidrs`;
  - naming example `prod-nsg-internal` instead of `prod-public` / `prod-nsg-web`;
  - the bastion now gets an SSH rule from its own address;
  - a note that one NAT gateway per region is the current limit.
- [X] T041 Run `pre-commit run --all-files` and `scripts/run-tests.sh` and fix any finding; `trivy config` has no new HIGH/CRITICAL findings
- [X] T042 Run `terraform -chdir=stacks/prod init` and `plan` with the read-only profile, if the owner has given local credentials, or rely on the PR plan. Confirm the counts are 0 to import, 18 to add, 0 to change, 0 to destroy, with only network and bastion resources (quickstart §3). Report anything unexpected.
- [X] T043 Open the PR, titled "Add prod network: private VCN, NAT and service gateways, emptied default rules, bastion (0 USD)". The body states:
  - stacks affected: prod;
  - cost: 0 USD;
  - rollback: revert and apply;
  - the constitution exception "VI: uat test for server-level changes";
  - the R1 outcome: uat and dev egress is open.
- [X] T044 (owner) Merge after `checks` passes; start `apply.yml` with root `prod` and the reviewed counts; then run a fresh plan, expecting no changes (FR-020)
- [X] T045 (owner) Read the network back per quickstart §5 and record it (IDs redacted) in `docs/proofs/0003-prod-network.md`, with the no-change plan
- [X] T046 (owner) Prove drift per quickstart §6: a clean manual run for both roots, then a hand-added NSG rule fails `prod` and updates the `drift` issue. Revert it, rerun clean, close the issue, and record the result in `docs/proofs/0003-prod-network.md`
- [X] T047 (owner) Prove the guards per quickstart §2 on a scratch branch that is never merged. Record which check failed for each change in `docs/proofs/0003-prod-network.md`
- [x] T048 (owner, deferred to the server brief; done 2026-12-17 on uat, see pons proof 0002 row 6) Once `app` and `workers` exist, widen the bastion allow-list per runbook `bastion-break-glass`, open a port-forwarding session to each, and record the result in that brief's proof. If either fails, add the fallback list of research R5 (`<env>-sl-bastion`: egress TCP 22 to the network's range only, no ingress) to `modules/network/main.tf`, with a test and a uat run. Then revert the allow-list.

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001–T003) → Foundational (T004–T012) → user stories → Polish.
- US1 (Phase 3) first: US2, US3 and US4 build on the VCN and subnets.
- US2 (T022–T023) and US3 (T024–T026) depend only on US1 and can run in either order.
- US5 (Phase 6) depends on T004 only; its tests can be written any time after Phase 2.
- US4 depends on US3 (the SSH rule goes in `internal`) and US1 (target subnet).
- US6 depends on nothing in code, but is proven only after T044.
- T044–T047 run after merge, by the owner. T048 waits for the server brief.

### Within each story

Tests first (they must fail), then resources, then outputs, then the checkpoint.

## Parallel Example

```text
# After Phase 2:
T013, T014, T015, T016   (US1 tests and trivy checks: different files)
T020, T021               (US2 test and trivy extension)
T027                     (US5 rejects runs)
T036, T037               (US6 workflow and runbook)
```

## Implementation Strategy

### MVP (User Story 1)

Phases 1–3 give a private network with gateways and routes. Do **not** apply it alone, though:
until US2 lands, the default list still allows SSH from the internet. The PR carries US1–US6
together.

### Incremental delivery

All stories ship in one PR and one apply (18 resources). Afterwards the owner proves US1, US2, US3
and US4 by read-back (T045), US6 by the drift run (T046), and US5 by the scratch-branch guards
(T047).
