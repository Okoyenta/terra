# Contract: `stacks/dev`, global and bootstrap changes

## `stacks/dev` (new root)

| File | Contents |
|---|---|
| `backend.tf` | `oci` backend, bucket `terraform-state`, key `stacks/dev/terraform.tfstate`; credentials by partial config |
| `versions.tf`, `.terraform.lock.hcl` | Terraform `~> 1.15.0`; `oracle/oci`, `cloudflare/cloudflare ~> 5.30`, `hashicorp/random` as prod; lock hashes for linux_arm64 and linux_amd64 |
| `providers.tf` | OCI and Cloudflare, as prod |
| `main.tf` | locals (tags `env = dev`, `stack = dev`), compartments and vault/key by name, `terraform_remote_state.global` (zone ids only), modules `network`, `alerts` (`dev-alerts`), `access` (`env = dev`), `tunnel` (`for_each = var.servers`, `alert_on_down = false`, adds `ssh-<role>` with `people-and-ci`), `server` (`nsg_ids = [internal]`) |
| `servers.tf` | `var.servers` (data-model.md) with its validations |
| `variables.tf` | `tenancy_ocid`, `region`, `oci_profile`, `cloudflare_account_id`, `alert_email` (sensitive), `ssh_public_keys` (optional), `availability_domain_offset` — typed, described, validated as prod |
| `outputs.tf` | data-model.md Outputs; no credential |
| `keys/*.pub` | owner's public keys (as prod) |
| `README.md` | terraform-docs, plus how to start/stop |
| `tests/dev.tftest.hcl` | research R11 |

Invariants (each asserted by a test):

- Only the `network`, `alert-topic`, `access`, `tunnel` and `server` modules; no resource blocks in
  the stack.
- No `state` argument reaches `oci_core_instance`.
- VCN `10.30.0.0/16`, one subnet `10.30.1.0/24`; no internet gateway, peering, DRG or LPG.
- `assign_public_ip = false`, `are_legacy_imds_endpoints_disabled = true`.
- Alarms' destination is `dev-alerts`; the tunnel's down alert is off.
- `code` is `people` only; `ssh-dev` is `people-and-ci`.
- The only remote state read is global's.

## `stacks/global` (PR 2)

`domain_appliedintelligent_com.tf`: `records_owned_elsewhere` gains `ssh-dev` and `code`
(owner `dev:tunnel`). Test: global's record guard accepts both and still rejects an unknown name.

## Modules

No change to `network`, `server`, `tunnel`, `access` or `alert-topic`. Their READMEs are unchanged.

## `bootstrap` (PR 1)

`identities.tf`:

- `dev-operator` gains `read alarms in compartment ai:dev` and the alarm-suppression grant in
  `ai:dev` (research R3).
- `pons` gains `read secret-bundles in compartment ai:dev where target.secret.name = 'pons-access-ci'`.
  (Amended by spec 011: moved to `pons-uat-dev`.)

`tests/invariants.tftest.hcl` asserts both, and that `dev-operator` still has no `manage` on
instances and nothing outside `ai:dev`. `specs/001-bootstrap-change-pipeline/contracts` and its
rights table are updated.
