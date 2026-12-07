# Proof: prod network applied and clean (spec 003, T044)

Recorded 2026-12-07. All runs from `main` through CI; IDs omitted.

## Apply (PR #15, then PR #16)

| Step | Run | Result |
|---|---|---|
| prod apply, first attempt | apply.yml | 13 added; bastion creation refused (404-NotAuthorizedOrNotFound) |
| bootstrap apply, PR #16: CI apply credential may `read instance-agent-plugins` and `inspect work-requests` (bastion prerequisites) | 47899269210 | 0 added, 1 changed, 0 destroyed |
| prod apply, second attempt | 47899478473 | 5 added (bastion `prodbastion`, 4 NSG rules), 0 changed, 0 destroyed |

## First fresh plan was not empty (drift issue #17)

Drift run 47923483454: `global` clean; `prod` planned 1 replace and 4 creates. Neither was real drift:

1. **Bastion replaced on every plan.** The module sent `bastion_type = "standard"`; OCI stores
   `STANDARD`. Fixed in PR #19 (no live change).
2. **NSG rules seen as deleted.** OCI puts `ListNetworkSecurityGroupSecurityRules` under
   `use network-security-groups`; the read-only plan credential had only `read`, so refresh saw
   all four rules as gone. Fixed in PR #18: `terraform-ci-plan` gains exactly
   `use network-security-groups ... where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'`
   in ai:prod and ai:dev. The same PR fixed `ci-identity`, which would have rewritten the `GROUP`
   inside that permission name.

| Step | Run | Result |
|---|---|---|
| bootstrap apply, PR #18 | 47926282623 | 0 added, 1 changed, 0 destroyed |
| drift check after PR #19 merged | 47926590286 | `global` and `prod` both clean (no changes) |

Issue #17 closed.

T044 is done (FR-020).

## Read-back (T045, quickstart §5)

Read with the owner's laptop profile through the OCI Python SDK (read-only calls), 2026-12-07:

| Check | Result |
|---|---|
| VCN | `prod-vcn` 10.10.0.0/16, DNS label `prod` |
| Internet gateways / DRGs / LPGs | 0 / 0 / 0 |
| Subnets | `prod-app` 10.10.1.0/24, `prod-data` 10.10.2.0/24; both no public IP, no internet ingress, default security list only |
| Route tables `prod-rt-app`, `prod-rt-data` | exactly 2 rules each: 0.0.0.0/0 → `prod-nat`; Oracle services → `prod-sgw` |
| NAT / SGW | `prod-nat` not blocking; `prod-sgw` for "All FRA Services In Oracle Services Network" |
| Default security list `prod-default-sl` | 0 ingress, 0 egress; the only security list in the VCN |
| Default route table `prod-default-rt` | 0 rules |
| Default DHCP `prod-default-dhcp` | VcnLocalPlusInternet, search domain `prod.oraclevcn.com` |
| `prod-nsg-internal` | internal-self (all, from itself); internal-ssh-bastion (TCP 22 from the bastion endpoint /32); internal-egress (all, to 0.0.0.0/0) |
| `prod-nsg-db-client` | no rules |
| `prod-nsg-mysql` | mysql-from-db-client (TCP 3306 from `prod-nsg-db-client`) |
| No ingress from 0.0.0.0/0 anywhere | confirmed |
| Bastion `prodbastion` | STANDARD, ACTIVE, allow-list `192.0.2.1/32`, max TTL 10800, endpoint in the app subnet, 0 sessions |

## Drift proof (T046, quickstart §6)

The first attempt found a gap: a rule added by hand to `prod-nsg-internal` (TCP 9 from
10.10.0.0/16, internal only) left drift run 47932334847 **clean**, because each NSG rule is its own
resource and Terraform never sees rules it did not create. PR #22 makes the network module read
each group's live rules and fail the plan unless they are exactly the rules in code.

| Step | Run | Result |
|---|---|---|
| PR #22 prod plan, probe rule present | 47933246815 | failed: "NSG prod-nsg-internal has rules that are not in code" |
| same plan after removing the probe | 47933246815 (rerun) | No changes |
| probe added again; drift on main | 47934942605 | `global` clean; `prod` failed, issue #23 opened with the error |
| probe removed; drift on main | 47935158258 | `global` and `prod` clean; issue #23 closed |

## Guard proof (T047, quickstart §2)

Scratch branch with all five violations, draft PR #21, closed unmerged.

| Change | What failed |
|---|---|
| `oci_core_internet_gateway` in the module | trivy TERRA-OCI-003 (CI `checks`, run 47929406083) |
| NSG ingress rule from 0.0.0.0/0 | trivy TERRA-OCI-004 (literal resource); test `no_inbound_from_outside` (rule in the module's map) |
| ingress rule on the default security list | test `default_security_list_empty`. Trivy cannot see nested blocks in raw input (spec 003 T021 note), so tests are the guard here |
| prod subnet `10.11.1.0/24` | `stacks/prod` plan and test: invalid value for `subnets` (main.tf line 29), outside the network |
| `bastion_client_cidrs = ["0.0.0.0/0"]` | `stacks/prod` plan and test: invalid value for `bastion_client_cidrs` (line 36); also the real prod plan (run 47929405795) |

Still open: T048 (bastion session, with the first server).
