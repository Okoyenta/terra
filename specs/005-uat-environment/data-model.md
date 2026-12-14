# Data Model: Throwaway uat environment (spec 005)

The "data" here is the set of resources, inputs and records the feature creates and reads.

## Lifecycles

| Group | Lives in | Created by | Removed by | Lifetime |
|---|---|---|---|---|
| uat run | `stacks/uat`, state `terraform-state-uat` / `stacks/uat/terraform.tfstate` | `uat.yml create` | `uat.yml destroy` or `uat-reaper.yml` | at most 3 h + one reaper interval |
| uat permanent | `stacks/global` (`uat.tf`), state `terraform-state` / `stacks/global/terraform.tfstate` | everyday `apply.yml` from `main` | a reviewed global PR | permanent |
| Rights | `bootstrap` | identity `apply.yml` | a reviewed bootstrap PR | permanent |

## uat run (stacks/uat)

### Servers list (`var.servers`)

| Field | Type | Default (`uat`) | Validation |
|---|---|---|---|
| key | string | `uat` | exactly one entry, key `uat` (one tunnel exists) |
| ocpus | number | 1 | whole, 1 to 4; total ≤ 1 (cost cap) |
| memory_gb | number | 6 | whole, ocpus to 64 × ocpus; total ≤ 6 (cost cap) |
| boot_gb | number | 50 | whole, 50 to 200; total ≤ 100 (cost cap) |
| subnet | string | `uat` | a key of the network's subnets |

### Resources per run

| Resource | Module | Name | Notes |
|---|---|---|---|
| VCN | network | `uat-vcn` | 10.20.0.0/16, no internet gateway, no peering |
| Subnet + route table | network | `uat-uat`, `uat-rt-uat` | 10.20.1.0/24, private |
| NAT gateway | network | `uat-nat` | needs the NAT limit of 3 |
| Service gateway | network | `uat-sgw` | Oracle services |
| Default list/route/DHCP | network | — | taken over and emptied |
| NSGs | network | `uat-nsg-internal`, `uat-nsg-db-client`, `uat-nsg-mysql` | server in `internal` only |
| Bastion | network | `uatbastion` | closed (192.0.2.1/32) |
| Instance | server | `uat-uat` | A1.Flex 1/6, Ubuntu 24.04 aarch64, 50 GB, no public IP, legacy IMDS off |
| Alarms ×3 | server | `uat-uat-down`, `-cpu`, `-memory` | to `uat-alerts` |
| time_static | stack | `created_at` | tag and output, informative (R6) |

Every OCI resource carries `env = uat`, `stack = uat`, `managed_by = terra`, `created_at`; the
instance also `role = uat`.

### Looked up by name (no state read, FR-007)

| What | Source | Rule |
|---|---|---|
| `ai/uat` compartment | `oci_identity_compartments` | exactly one |
| availability domains | `oci_identity_availability_domains` | offset input for capacity retry |
| `server-uat-tunnel-token` | `oci_vault_secrets` in `ai/uat` | exactly one, ACTIVE |
| `pons-access-ci` (uat) | `oci_vault_secrets` in `ai/uat` | exactly one, ACTIVE; id only, for the summary |
| `uat-alerts` | `oci_ons_notification_topics` in `ai/uat` | exactly one, ACTIVE |

### Inputs set by the workflow

| Variable | From | Use |
|---|---|---|
| `run_branch` | `github.ref_name` | output `branch` |
| `run_commit` | `github.sha` | output `commit`; destroy checks it out (R8) |
| `availability_domain_offset` | capacity retry | AD choice, ignored after creation |
| `tenancy_ocid`, `region`, `oci_profile` | environment `uat` | provider, lookups |

### Outputs (handover, FR-004)

`ssh_hostname`, `private_ips`, `instance_ids`, `tags`, `compartment`, `access_secret_id`, `branch`,
`commit`, `created_at`. No secret values.

## uat permanent (stacks/global/uat.tf)

| Resource | Module | Name | Notes |
|---|---|---|---|
| Access policies ×2 | access (`env = uat`) | `uat-people`, `uat-ci` | owner's email; service token `uat-ci` |
| Service token | access | `uat-ci` | 1 year; expiry alert (WARNING) |
| Vault secret | access | `pons-access-ci` in `uat-vault` | read by pons (R3) |
| Tunnel | tunnel (`env = uat`, `role = uat`) | `uat-uat` | remote-managed config |
| Route | tunnel | `ssh-uat` → `ssh://localhost:22` | `people-and-ci` |
| CNAME | tunnel | `ssh-uat.appliedintelligent.com` | proxied, comment marker |
| Access application | tunnel | `uat-uat-ssh-uat` | policies `uat-people`, `uat-ci` |
| Vault secret | tunnel | `server-uat-tunnel-token` in `uat-vault` | read by the uat server at first boot |
| Notification policy | tunnel | `uat-uat tunnel down` | `enabled = false` (R11) |
| Topic + subscription | alert-topic | `uat-alerts` in `ai/uat` | owner's email, confirmed once |

The vault `uat-vault` and key `uat-secrets-key` already exist (bootstrap) and are found by name.
global's DNS guard lists `ssh-uat` in `records_owned_elsewhere` (R12).

## Rights (bootstrap)

| Identity | Change |
|---|---|
| `terraform-ci` | + `use vaults`, `use keys`, `manage secret-family`, `manage ons-family` in `ai:uat` |
| `terraform-ci-plan` | + `read vaults`, `read keys`, `read secrets` (metadata, never bundles), `read ons-family` in `ai:uat` |
| `terraform-uat` | `manage all-resources` → the family list in research R3; state-bucket rules unchanged |
| `pons` | + `read secret-bundles in ai:uat where target.secret.name = 'pons-access-ci'` (amended by spec 011: moved to `pons-uat-dev`) |
| uat server identity | unchanged (reads `ai:uat` secret bundles) |

## State transitions of a uat

```text
none ──create (guard passes)──▶ creating ──apply ok──▶ running ──destroy / reaper──▶ destroying ──▶ none
  ▲                                │ apply fails                                        │ leftovers
  │                                ▼                                                    ▼
  └──────── destroy / reaper ◀── partial                                  orphan (run fails, owner told)
create while running/partial/orphan ──▶ refused, nothing changes
```

Age rule (reaper, R6): `nothing` (no VCN or instance in `ai/uat`), `keep` (all younger than 3 h),
`expired` (any older than 3 h, unparseable or in the future).

## Commit status `uat-tested` (R10)

| Set by | When | State |
|---|---|---|
| `checks.yml` `uat-required` | PR touches no server-level path | success "not server-level" |
| `checks.yml` `uat-required` | PR touches a server-level path | failure "needs uat create on <sha7>" |
| `uat.yml` create | successful create on that SHA | success "uat create <run url>" |
