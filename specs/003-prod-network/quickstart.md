# Quickstart: validating the prod network

The owner runs this end to end. Agents may run steps 1–2 only. Applies need the owner's explicit
approval (constitution, Agent Working Agreements).

## 1. Local checks (no cloud access)

```bash
pre-commit run --all-files     # fmt, validate, tflint, trivy incl. TERRA-OCI-002..007, terraform-docs
scripts/run-tests.sh           # modules/network + stacks/prod suites, behind the unroutable proxy
```

Expected: all pass. `rejects_*` runs pass because the plan fails as intended.

## 2. Prove the guards bite (scratch branch, never merged)

| Change | Expected |
|---|---|
| add `resource "oci_core_internet_gateway"` to the module | trivy TERRA-OCI-003 fails |
| add an NSG ingress rule from `0.0.0.0/0` | trivy TERRA-OCI-004 fails and `no_inbound_from_outside` fails |
| add an ingress rule to the default security list | TERRA-OCI-004 and `default_security_list_empty` fail |
| set a prod subnet to `10.11.1.0/24` | plan fails: subnet outside the network |
| set `bastion_client_cidrs = ["0.0.0.0/0"]` | plan fails on `bastion_client_cidrs` |

## 3. Pull request

- Title: "Add prod network: private VCN, NAT and service gateways, emptied default rules, bastion (0 USD)".
- The body cites the constitution exception "VI: uat test for server-level changes" and states:
  cost 0 USD; rollback = revert the PR and apply, since nothing depends on the network yet.
- The posted `prod` plan shows **0 to import, N to add, 0 to change, 0 to destroy**, and only
  network and bastion resources. Expected N = 18: VCN, default security list, default route table,
  default DHCP options, NAT, SGW, 2 route tables, 2 subnets, 3 NSGs, 4 NSG rules, bastion.
- `checks` passes.

## 4. Apply (owner)

Start `apply.yml` with root `prod` and the reviewed counts. Then:

```bash
terraform -chdir=stacks/prod plan     # expect: No changes.
```

## 5. Read back (owner, OCI CLI, prod compartment)

| Check | Expected |
|---|---|
| `oci network internet-gateway list --vcn-id <vcn>` | `[]` |
| `oci network subnet get` ×2 | `prohibit-public-ip-on-vnic: true`, `prohibit-internet-ingress: true` |
| `oci network route-table get` ×2 | exactly 2 rules: `0.0.0.0/0` → NAT, services → SGW |
| `oci network security-list get --security-list-id <default>` | `ingress-security-rules: []`, `egress-security-rules: []` |
| `oci network route-table get --rt-id <default rt>` | `route-rules: []` |
| `oci network dhcp-options get --dhcp-id <default dhcp>` | `VcnLocalPlusInternet`, search domain `prod.oraclevcn.com` |
| `oci network nsg rules list` ×3 | as data-model; no source `0.0.0.0/0` |
| `oci bastion bastion get` | allow-list `["192.0.2.1/32"]`, max TTL 10800 |
| `oci bastion session list --bastion-id <id>` | `[]` |

Record outputs (IDs redacted) in `docs/proofs/0003-prod-network.md`.

## 6. Drift

- Start `drift.yml` by hand: both `global` and `prod` pass, and no issue is touched.
- Add a rule to `prod-nsg-internal` by hand, then start the check: the `prod` leg fails, and the
  `drift` issue gets the prod plan. Remove the rule by hand, rerun to a clean result, and close the
  issue with a note.
