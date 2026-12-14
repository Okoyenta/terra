# Contract: stacks, modules and rights

## `stacks/uat`

- **Backend**: `oci`, bucket `terraform-state-uat`, key `stacks/uat/terraform.tfstate`; namespace,
  region and profile by partial config.
- **Providers**: `oci`, `time` only. No `cloudflare`, no `terraform_remote_state`. Tests assert
  both.
- **Module calls**: `network` (inputs in research R4), `server` (`for_each = var.servers`, NSG
  `internal` only). No other resource besides `time_static.created_at`.
- **Variables**: `tenancy_ocid`, `region`, `oci_profile`, `servers` (data-model), `run_branch`,
  `run_commit`, `availability_domain_offset`, `ssh_hostname` (default
  `ssh-uat.appliedintelligent.com`), `ssh_public_keys` (optional; default from `keys/*.pub`). Each
  typed, described and validated.
- **Outputs**: as data-model "Outputs". None sensitive; no secret value.

## `stacks/global` (changed)

- New file `uat.tf` with `module "uat_access"`, `module "uat_tunnel"`, `module "uat_alerts"` and
  the `ai/uat` compartment, `uat-vault` and `uat-secrets-key` lookups (by name, postconditions).
- `module "uat_tunnel"`: `routes = { "ssh-uat" = { service = "ssh://localhost:22", access =
  "people-and-ci" } }`, `access_policy_ids = module.uat_access.policy_ids`, `alert_on_down =
  false`, tags `env = uat`, `stack = global`.
- `domain_appliedintelligent_com.tf`: `records_owned_elsewhere` gains `ssh-uat`
  (owner `global:uat_tunnel`).
- New outputs: `uat_tunnel_id`, `uat_token_secret_id`, `uat_access_secret_id` (ids only).
- Tests: the uat tunnel has exactly one route, to `localhost:22`, behind Access with `uat-people`
  and `uat-ci`; down alert disabled; secrets in the uat vault; topic in `ai/uat`.

## `modules/tunnel` (changed)

- New input `alert_on_down` (bool, default `true`, description and type). The notification
  policy's `enabled` takes it. Defaults keep prod's plan unchanged (asserted by prod's tests).
- README regenerated.

## `modules/network`, `modules/server`, `modules/access`, `modules/alert-topic`

- Unchanged. uat's tests exercise them with uat inputs.

## `bootstrap` (changed)

| Identity | Statements added or replaced |
|---|---|
| `terraform-ci` | `use vaults`, `use keys`, `manage secret-family`, `manage ons-family` in `compartment ai:uat` |
| `terraform-ci-plan` | `read vaults`, `read keys`, `read secrets`, `read ons-family` in `compartment ai:uat` (never `secret-bundles`: any same-repository branch can reach this credential) |
| `terraform-uat` | replace `manage all-resources in compartment ai:uat` with: `manage virtual-network-family`, `manage instance-family`, `manage volume-family`, `manage bastion-family`, `manage alarms`, `read metrics`, `read instance-agent-plugins`, `inspect work-requests`, `read secrets`, `read ons-topics`, `use ons-topics` in `compartment ai:uat` |
| `pons` | `read secret-bundles in compartment ai:uat where target.secret.name = 'pons-access-ci'` (amended by spec 011: moved to `pons-uat-dev`) |

- `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md` gains rows for
  `server-uat-tunnel-token` and `pons-access-ci` (uat vault), writer global, readers as above.
- `scripts/scope-proof.sh uat` gains cases: read a uat secret bundle (refused), schedule deletion of
  `uat-vault` (refused), list prod instances (refused), read `terraform-state` (refused).

## Constitution and documents

- `.specify/memory/constitution.md`: remove the Active Exception "VI: uat test for server-level
  changes" (PATCH bump).
- `docs/runbook.md`: new entries `uat-test` (procedure), `uat-nat-limit`, `uat-reaper-failed`,
  `uat-orphan`; `tunnel-token-rotate` and `access-token-rotate` mention the uat tokens.
- Build guide: uat section updated (own NAT, permanent tunnel in global, age from OCI time, 50 GB).
- `CLAUDE.md` "Current state" updated.
