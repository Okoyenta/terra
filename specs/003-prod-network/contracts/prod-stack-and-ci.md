# Contract: `stacks/prod` and CI changes

## `stacks/prod`

| File | Content |
|---|---|
| `backend.tf` | `oci` backend, bucket `terraform-state`, key `stacks/prod/terraform.tfstate`; namespace/region/profile as partial config |
| `versions.tf` | `required_version = "~> 1.15.0"`; `oracle/oci ~> 9.15` |
| `providers.tf` | `provider "oci" { region = var.region, config_file_profile = var.oci_profile }` |
| `variables.tf` | `tenancy_ocid` (starts `ocid1.tenancy.`), `region` (`^[a-z]+-[a-z]+-[0-9]+$`), `oci_profile` (non-empty, default `DEFAULT`) |
| `main.tf` | compartment lookup `ai` → `prod` by name; `module "network"` with `env = "prod"`, `cidr = "10.10.0.0/16"`, `subnets = { app = { cidr = "10.10.1.0/24" }, data = { cidr = "10.10.2.0/24" } }`, `bastion_client_cidrs = ["192.0.2.1/32"]`, tags `{ env = "prod", stack = "prod", managed_by = "terra" }` |
| `outputs.tf` | re-exports the network module outputs (for the server and database briefs in this stack) |
| `tests/prod.tftest.hcl` | prod values: ranges as above; plan contains only network resources; bastion allow-list is the placeholder |
| `.terraform.lock.hcl` | `linux_arm64` + `linux_amd64` hashes |
| `README.md` | terraform-docs |

No `*.tfvars` is needed: every value is either a non-secret constant in code or a CI secret
already passed as `TF_VAR_*`.

## `.github/workflows/plan.yml`

- The root is detected as before (`stacks/prod` is picked up automatically).
- **New `allow-destroy` guard** (constitution VI), after the plan comment is posted: when
  `matrix.root == 'prod'` and the plan text has a line matching `will be destroyed` or
  `must be replaced`, the job fails unless the PR carries the label `allow-destroy`. The failure
  message names the addresses. Adding the label re-runs the workflow (`labeled` event).

## `.github/workflows/apply.yml`

- `root` choice: `[bootstrap, global, prod]`. `prod` uses `everyday-apply` and the existing
  count check.

## `.github/workflows/drift.yml`

- `matrix.root: [global, prod]`. Same read-only environment, the same single `drift` issue, and
  the same failure rules.

## `docs/runbook.md`

- `bastion-break-glass` (new): when Cloudflare Tunnel/Access is down and a prod server must be
  reached. Steps: PR setting `bastion_client_cidrs` to your `/32` → plan → apply → create a
  session in the console or CLI (≤ 3 h) → work → revert PR → apply → record in the incident.
- `drift` (existing): note that it now covers `prod`, and that bastion sessions are never drift.
- `allow-destroy` (new): what the guard means and when the label may be added (only with the
  reason and rollback path stated in the PR).

## Proof

`docs/proofs/0003-prod-network.md`: an OCI CLI read-back of the VCN, subnets, route tables, default
security list, NSG rules, gateways and bastion (sessions = 0); the post-apply plan showing no
changes; the first drift run with both roots passing.
