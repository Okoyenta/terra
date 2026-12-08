# Contract: bootstrap and global changes (applied before prod)

## PR 1 — `bootstrap` (R13)

| File | Change |
|---|---|
| `bootstrap/variables.tf` | `everyday_account_permissions` default += `"Notifications Write"`. `global_plan_account_permissions` default += `"Cloudflare Tunnel Read"`, `"Access: Apps and Policies Read"`, `"Access: Service Tokens Read"`, `"Notifications Read"`; the existing validation keeps it read-only. `pons_secret_names` default += `"pons-access-ci"`. |
| `bootstrap/cloudflare.tf` | Comment on `global-plan`: it is the read token of every everyday plan and drift run (global and prod), not of global only. |
| `bootstrap/tests/invariants.tftest.hcl` | Assert the global-plan token's groups all end in ` Read`, and that `pons` may read `pons-access-ci`. |
| `specs/001-…/contracts/vault-secrets.md` | Add rows `server-app-tunnel-token` and `server-workers-tunnel-token` (prod servers read them), and `pons-access-ci` (pons). |

**Expected plan**: tokens `everyday` and `global-plan` update in place; policy `pons-policy` updates
in place; `0 to add, 3 to change, 0 to destroy`. The counts are confirmed on the PR. A `-/+` on a
token is a stop: its value would change and the GitHub secrets would need updating.

**Not changed**: the OCI rights of `terraform-ci`, `terraform-ci-plan` and `prod-servers` already
cover this brief.

## PR 2 — `global` (R6)

| File | Change |
|---|---|
| `stacks/global/domain_appliedintelligent_com.tf` | Remove record `a-root` (A `appliedintelligent.com` 204.168.176.4). Add `records_owned_elsewhere`: the five prod hostnames → `"prod"`. |
| `stacks/global/domains.tf` | Pass `records_owned_elsewhere = try(each.value.records_owned_elsewhere, {})` to `module.dns`. |
| `modules/dns` | See contracts/modules.md. |
| `stacks/global/tests/global.tftest.hcl` | The apex has no A record; the owned names are exactly the five. |

**Expected plan**: `0 to add, 0 to change, 1 to destroy` (the apex A record). global has no
`allow-destroy` guard. The PR states why: nobody uses the apex (spec US5). Rollback: re-add the
record by PR.

**Ordering rule**: PR 2 is applied before PR 3 is merged. Until PR 3 is applied,
appliedintelligent.com has no apex record, which is accepted because it has no users.
