# Research: Prod Network — Reusable Private Network Module

All unknowns from the plan's Technical Context are resolved here. Sources are Oracle's
documentation and the `oracle/oci` provider registry docs.

## R1 — Shared egress hub for uat and dev (spec Q1 option B): not possible

- **Finding**: Oracle's documentation rules out spoke networks leaving through a hub network's NAT
  gateway:
  - [NAT gateway](https://docs.oracle.com/en-us/iaas/Content/Network/Tasks/NATgateway.htm):
    "A NAT gateway can be used only by resources in the gateway's own VCN. If the VCN is peered with
    another, resources in the other VCN can't access the NAT gateway."
  - [Transit routing](https://docs.oracle.com/en-us/iaas/Content/Network/Tasks/transitrouting.htm):
    "A VCN route table associated with a DRG attachment can have only rules that target a service
    gateway, a private IP, or a local peering gateway."
  - The only documented shared-egress pattern routes spokes to a private IP: a NAT server in the
    hub.
- **Decision** (owner, 2026-12-07): prod gets its own NAT gateway, the region's one allowed. uat and
  dev egress is decided in their own briefs. No hub, no peering, no constitution amendment, no
  bootstrap change. The owner also rejected NAT on a prod server, because it would give uat and dev
  a path to prod (constitution IV).
- **Alternatives rejected**: a hub NAT server (uses free compute, needs patching, single point of
  failure, pons work); NAT on a prod server (breaks IV); raising the limit to 3 (deferred by the
  owner; to be raised again at brief 6).

## R2 — Taking over the default security list

- **Decision**: `oci_core_default_security_list` with
  `manage_default_resource_id = oci_core_vcn.this.default_security_list_id` and no
  `ingress_security_rules` or `egress_security_rules` blocks. Terraform then owns the list. The
  first apply removes the cloud's SSH-from-anywhere rule, its ICMP rules and its allow-all egress
  rule.
- **Rationale**: this is the provider's documented way to manage a VCN's default list. It is
  created in the same apply as the VCN, so the open rule never applies to anything: no VNIC exists
  yet, and subnets are created after it.
- **Subnets**: each subnet sets `security_list_ids = [<default list id>]` explicitly. That ties the
  subnet to the emptied list and orders the apply, list first. All per-workload rules live in NSGs
  (constitution III: "security lists stay minimal").
- **Consequence**: a VNIC with no NSG gets no traffic at all, in or out. Every server joins
  `internal` (server brief), which carries the egress rule.
- **Alternatives rejected**: a separate custom empty security list (the default list would still
  exist with its open rule and would show up in audits); leaving egress in the default list (the
  spec says "emptied", and egress through the NSG is per-workload, as III asks).

## R3 — Subnets and gateways

- **Decision**: regional subnets (no availability domain) with `prohibit_public_ip_on_vnic = true`
  and `prohibit_internet_ingress = true`. One `oci_core_nat_gateway` with
  `block_traffic = false`. One `oci_core_service_gateway` for the service whose name matches
  `All .* Services In Oracle Services Network`, looked up with `data.oci_core_services`, so no
  OCID is hard-coded. No `oci_core_internet_gateway`, `oci_core_drg*` or
  `oci_core_local_peering_gateway`.
- **Routes**: one route table per subnet with exactly two rules: `0.0.0.0/0` (`CIDR_BLOCK`) → NAT
  gateway, and the services CIDR label (`SERVICE_CIDR_BLOCK`) → service gateway. This is Oracle's
  standard private-subnet pattern; the more specific service route wins for Oracle services.
- **Per-subnet tables** (not one shared table): the data subnet can later get a different route
  without touching the app subnet, and the cost is the same (zero).
- **The VCN's default route table and DHCP options** are taken over too (analysis C1), so a hand
  change shows as drift (constitution I): `oci_core_default_route_table` with
  `manage_default_resource_id = oci_core_vcn.this.default_route_table_id` and no `route_rules`;
  `oci_core_default_dhcp_options` with `manage_default_resource_id =
  oci_core_vcn.this.default_dhcp_options_id`, options `DomainNameServer` =
  `VcnLocalPlusInternet` and `SearchDomain` = `<dns_label>.oraclevcn.com` (what the cloud sets
  already, so the takeover changes nothing). No subnet uses the default route table.
- **DNS labels**: VCN `prod`, subnets `app` and `data` (alphanumeric, at most 15 characters,
  validated), so hosts resolve as `<host>.app.prod.oraclevcn.com`.

## R4 — Security groups

- **Decision**: three NSGs per network, with rules as separate
  `oci_core_network_security_group_security_rule` resources, `for_each` over a local rule map so
  tests can inspect every rule:
  - `internal`: ingress, all protocols, source = the `internal` NSG itself; ingress, TCP 22, source
    = the bastion's private endpoint IP `/32` (FR-012); egress, all protocols, to `0.0.0.0/0`
    (needed to use the NAT and service gateways; egress is not restricted by III).
  - `db-client`: no rules. It is a marker group: the server brief adds `app` and `workers` to it.
  - `mysql`: ingress TCP 3306, source = the `db-client` NSG. No egress rule: NSG rules are stateful,
    so replies are allowed.
- **Rationale**: NSG-to-NSG sources mean "free talk between prod servers" and "only app and workers
  reach the database" follow membership, which the `servers` map controls. No IP address in a rule
  goes stale when a server is replaced.
- **Alternatives rejected**: CIDR-based rules on the subnets (any future server in the data subnet
  would reach MySQL); putting `app`/`workers` NSG ids in `mysql` per role (one more NSG per role for
  the same effect).
- **Port 33060** (MySQL X protocol) stays closed (spec assumption).

## R5 — Bastion

- **Decision**: one `oci_bastion_bastion`, `bastion_type = "standard"`, target subnet = app subnet,
  `client_cidr_block_allow_list = ["192.0.2.1/32"]` (TEST-NET-1, RFC 5737: a documentation address
  nobody can use), `max_session_ttl_in_seconds = 10800` (3 hours, the service maximum). No
  `oci_bastion_session` anywhere.
- **Name**: `prodbastion` (`<env>bastion`). Confirmed: "Only alphanumeric characters are
  supported" ([create a bastion](https://docs.oracle.com/en-us/iaas/Content/Bastion/Tasks/create-bastion.htm)).
  Recorded in spec FR-018 as the one exception to `<env>-<kind>`.
- **Documented requirements** ([create a bastion](https://docs.oracle.com/en-us/iaas/Content/Bastion/Tasks/create-bastion.htm),
  [session troubleshooting](https://docs.oracle.com/en-us/iaas/Content/Bastion/Tasks/troubleshooting_connect_session_failed.htm)):
  - a private subnet, and a service gateway with a route rule: met (R3);
  - a maximum session length of 30–180 minutes: 180 is chosen;
  - at most 20 allow-list entries;
  - targets can sit in another subnet "from which the target resource's subnet accepts network
    traffic", so a bastion in `app` reaches `workers` in `data` through the `internal` SSH rule
    (analysis U3, resolved);
  - the target "must allow incoming network traffic from the bastion on the target port": met by
    the `internal-ssh-bastion` rule. NSG rules apply alongside security lists, so an NSG rule
    serves where the docs show a security-list rule.
- **Open (analysis U1)**: the docs say nothing about outbound rules for the bastion's private
  endpoint, which cannot join an NSG, while the subnet's only security list is empty. This cannot
  be settled without a server. **Decision**: keep the default list empty, and prove a real
  port-forwarding session to `app` and to `workers` in the server brief (tasks T048). **Fallback**
  if it fails: a security list `<env>-sl-bastion` on the bastion's subnet with one egress rule,
  TCP 22 to the network's range, and no ingress rule, added beside the empty default list.
- **Settled 2026-12-17 (T048), on uat**: the session authenticated but its connection to the server
  timed out. With the fallback list it worked, before and after pons's firewall. The fallback is now
  the decision, for every network built from this module.
- **Creating a bastion needs more than `bastion-family`** (found at the first prod apply,
  2026-12-07: `CreateBastion` returned `404-NotAuthorizedOrNotFound` twice; the limit was 5 with 0
  used). Oracle's [Bastion policy reference](https://docs.oracle.com/en-us/iaas/Content/Bastion/Reference/bastionpolicyreference.htm):
  "To create a bastion or session, users require … Read compute instance agent (Oracle Cloud Agent)
  plugins; Inspect work requests". The everyday apply credential gains
  `read instance-agent-plugins` and `inspect work-requests` in `ai:prod` and `ai:dev` (bootstrap
  change, PR after #15). The first apply created 13 of 18 resources; the bastion and the 4 NSG
  rules (which wait for its address) follow once the policy is applied.
- **Session type**: port forwarding is the break-glass default, because it needs no agent plugin.
  Managed SSH needs the Oracle Cloud Agent Bastion plugin on the server (server brief).
- **Inside the network module**: the bastion belongs to the network: its SSH rule references its
  private IP. Keeping both in one module avoids a module depending on a sibling's resources
  (constitution V), and uat and dev get the same break-glass path at zero cost.
- **Allow-list validation**: every entry is a valid IPv4 CIDR with a prefix of `/24` or narrower; it
  is never `0.0.0.0/0`, and the list holds at least one entry. In an incident the owner changes the
  prod stack's value to their own `/32` by PR, applies it, and reverts it afterwards (runbook
  `bastion-break-glass`).
- **Sessions**: opened by hand (`oci bastion session create-port-forwarding` or managed SSH). They
  are not Terraform resources, so they never show in a plan and are never drift.

## R6 — Range validation without cloud access

- **Decision**: input `validation` blocks (Terraform ≥ 1.9 lets a validation refer to other
  variables and locals; we pin 1.15). IPv4 math uses only built-in functions: split the address into
  octets and compute an integer. Network start = integer of `cidrhost(x, 0)`; size =
  `pow(2, 32 - prefix)`.
  - Shape: `can(cidrnetmask(x))`, IPv4 only, and canonical (`cidrsubnet(x, 0, 0) == x`, so
    `10.10.1.5/16` is rejected).
  - Private: inside 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16.
  - Prefix bounds: network /16–/24; subnets /24–/28.
  - Each subnet lies inside the network; no two subnets overlap (interval test over every pair).
  - Subnet names and DNS labels: `^[a-z][a-z0-9]{0,14}$`; at least one subnet.
- **Rationale**: the plan fails with a message naming the input, which is what FR-010 asks for and
  what `terraform test` with `expect_failures` can prove (FR-014).
- **Alternatives rejected**: `cidrcontains` (OpenTofu only, not Terraform); preconditions on a
  resource (they work, but error messages point at a resource rather than the input).

## R7 — Proving the safety rules: tests and static checks

- **Decision**, in two layers:
  1. **Static (trivy custom checks, `.trivy/checks`)**, run in pre-commit and CI on all code.
     `TERRA-OCI-003` (no internet gateway) and `TERRA-OCI-004` (no internet ingress on NSG rules)
     already exist. This brief:
     - ~~extends TERRA-OCI-004 to security-list `ingress_security_rules`~~: **not possible**
       (implementation finding). Trivy's raw Terraform input has no nested blocks, so rules inside
       a security list are invisible to it (`.trivy/README.md`). NSG rules built with `for_each`
       are also invisible, because their values are expressions. Both are proved by the module
       tests `default_security_list_empty` and `no_inbound_from_outside` instead;
     - adds `TERRA-OCI-005` (subnet must set `prohibit_public_ip_on_vnic = true`);
     - adds `TERRA-OCI-006` (no `oci_core_drg`, `oci_core_drg_attachment`,
       `oci_core_local_peering_gateway` or `oci_core_remote_peering_connection`, constitution IV);
     - adds `TERRA-OCI-007` (no `oci_bastion_session`);
     - extends the known-bad fixture so checks.yml proves each new check fires.
  2. **Plan with mocks (`terraform test`)** on `modules/network` and `stacks/prod`, behind the
     existing unroutable proxy. Assertions on the rule map: every ingress source is an NSG id or
     a `/32` inside the VCN; the default list has zero rules; both subnets prohibit public IP and
     internet ingress; each route table has exactly the two expected targets; `mysql` admits only
     `db-client` on 3306; the bastion allow-list contains no `/0`. `expect_failures` runs cover
     every invalid-range case in FR-014.
- **Rationale**: a test can only refer to resources that exist. "No internet gateway" or "no
  session" is a statement about the absence of a resource type, which is what a static check
  proves. The values (sources, flags, routes) are what plan tests prove.
- **Mock data**: `data.oci_core_services` and the compartment lookups are overridden in tests
  (`override_data`), as global does for its live reads.

## R8 — Prod stack wiring

- **Root** `stacks/prod`: `backend.tf` (key `stacks/prod/terraform.tfstate`, partial config as
  global), `versions.tf` (`oracle/oci ~> 9.15` only; Cloudflare comes with the server brief),
  `providers.tf` (same as global's oci provider), `variables.tf` (`tenancy_ocid`, `region`,
  `oci_profile`, typed and validated), `main.tf` (compartment lookup and `module "network"`),
  `outputs.tf`.
- **Compartment**: found by name, `ai` under the tenancy, then `prod` under `ai`, using
  `data.oci_identity_compartments`; the CI identities already have `inspect compartments in
  tenancy`. No OCID is hard-coded, and bootstrap state is not read.
- **Credentials**: `terraform-ci` / `terraform-ci-plan` already manage / read
  `virtual-network-family` and `bastion-family` in `ai:prod`. The plan credential's `read` covers
  NSGs, gateways, route tables and bastions. **No bootstrap change** (spec assumption confirmed).
- **Lock file**: `terraform providers lock -platform=linux_arm64 -platform=linux_amd64` for the
  new root.

## R9 — CI changes

- **`plan.yml`**: the root is detected automatically (`scripts/changed-roots.sh` scans `stacks/*`).
  New: the **`allow-destroy` guard** (constitution VI). It has not been built yet because no prod
  stack existed. For root `prod`, if the plan text contains `will be destroyed` or
  `must be replaced` and the PR lacks the `allow-destroy` label, the job fails after posting the
  plan comment. The comment already lists destroyed/replaced addresses.
- **`apply.yml`**: add `prod` to the `root` choice. It uses the `everyday-apply` environment and
  the existing count check, with no other change.
- **`drift.yml`**: matrix `root: [global, prod]`. Extra `TF_VAR_*` values are harmless:
  Terraform ignores environment variables for undeclared variables.
- **`checks.yml`**: no change beyond the new trivy checks and fixture assertions, which run through
  the existing steps.

## R10 — Cost

- VCN, subnets, route tables, security lists, NSGs, NAT gateway, service gateway: no charge
  ([OCI networking pricing](https://www.oracle.com/cloud/networking/pricing/)). The NAT gateway
  has no hourly or processing fee; outbound internet data is free up to 10 TB a month.
- Bastion: free service; sessions are also free.
- **0 USD a month.**

## R11 — Spec items confirmed or adjusted

| Spec item | Result |
|---|---|
| FR-004 "no other route" | Exactly two rules per subnet table (R3). |
| FR-006 empty default list | R2. |
| FR-008 `db-client` | Empty marker NSG (R4). |
| FR-011 bastion name | `prodbastion`, letters and digits only, confirmed by Oracle's docs (R5); recorded in FR-018. |
| FR-012 SSH from the bastion only | Rule in `internal` from the bastion's private IP `/32` (R4). |
| FR-013 tests | Split into static checks and plan tests (R7). |
| FR-017 drift | Matrix entry (R9). |
| FR-018 names | `prod-vcn`, `prod-app`, `prod-data`, `prod-nat`, `prod-sgw`, `prod-rt-app`, `prod-rt-data`, `prod-nsg-internal`, `prod-nsg-db-client`, `prod-nsg-mysql`, `prod-default-sl`, `prod-default-rt`, `prod-default-dhcp`, `prodbastion`. |
| Constitution VI `allow-destroy` | Built here (R9), since this is the first prod stack. |
