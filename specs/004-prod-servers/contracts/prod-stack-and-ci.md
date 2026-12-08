# Contract: `stacks/prod` and CI changes

## `stacks/prod`

| File | Change |
|---|---|
| `versions.tf` | Add `cloudflare/cloudflare ~> 5.30`, `hashicorp/random ~> 3.7` and `BetterStackHQ/better-uptime` (minor pin at implementation). |
| `providers.tf` | Add `provider "cloudflare" {}` (token from `CLOUDFLARE_API_TOKEN`) and `provider "betteruptime" {}` (token from `BETTERUPTIME_API_TOKEN`). No credentials in code. |
| `variables.tf` | Add the variables in the table below. |
| `servers.tf` (new) | `variable "servers"` (data-model.md) with prod's two entries as default; per-entry validations; the totals guard. |
| `main.tf` | Look up the ADs, vault and key (R3, R4); `terraform_remote_state.global` (oci backend, key `stacks/global/terraform.tfstate`, namespace from `data.oci_objectstorage_namespace`) for `zone_ids["appliedintelligent.com"]`; call `module "alerts"` (`alert-topic`, `prod-alerts`), `module "access"`, `module "tunnel"` (for_each `servers`), `module "server"` (for_each `servers`) and `module "site_monitors"` (`uptime-monitor`, hostnames = every public hostname). |
| `keys/owner.pub`, `keys/pons-ci.pub` (new) | Public SSH keys, supplied by the owner. |
| `outputs.tf` | Add the outputs in the table below. |
| `tests/prod.tftest.hcl` | Extend it with the tests below. |
| `.terraform.lock.hcl`, `README.md` | Regenerated; lock with `linux_arm64` and `linux_amd64`. |

New variables in `variables.tf`:

| Variable | Type | Default | Notes |
|---|---|---|---|
| `cloudflare_account_id` | string | none | 32 hex; already `TF_VAR_` in every workflow |
| `alert_email` | string, sensitive | none | owner's email for alarms and Access; already `TF_VAR_` |
| `free_ocpus` | number | 2 | 1–4; raise only after an invoice confirms (constitution II) |
| `free_memory_gb` | number | 12 | 1–24; same rule |
| `free_storage_gb` | number | 200 | 47–200 |
| `availability_domain_offset` | number | 0 | 0–2; set only by the apply retry loop (R7) |
| `sites_monitored` | bool | `false` | turns the site monitors on; set by the pons brief that serves the sites (FR-022) |

New outputs in `outputs.tf`, for pons; ids only (FR-025):

| Output | Value |
|---|---|
| `server_private_ips` | map role → IP |
| `server_ids` | map role → OCID |
| `tunnel_ids` | map role → UUID |
| `tunnel_token_secret_ids` | map role → vault secret OCID |
| `access_ci_client_id` | service token client id |
| `access_ci_secret_id` | `pons-access-ci` OCID |
| `alert_topic_id` | topic OCID |
| `hostnames` | map role → map label → FQDN |

Changing any of these outputs later needs a linked pons change.

### Prod tests (FR-021)

- `servers_as_planned`: exactly `app` (1/6/50, subnet app) and `workers` (1/6/100, subnet data);
  both in `internal` and `db-client`.
- One run per limit, using `expect_failures = [var.servers]`:
  - `over_cores`: 2 + 1 cores;
  - `over_memory`: 6 + 7 GB;
  - `over_disk`: 50 + 151 GB, where each disk is valid but the total is 201 GB;
  - `boot_too_small`: 46 GB;
  - `bad_ratio`: 1 core with 65 GB;
  - `duplicate_hostname`: the same route label on two servers.
- `raised_limits_allow`: with `free_ocpus = 4` and `free_memory_gb = 24`, a 2/12 + 2/12 list
  plans.
- `third_server_derives`: adding `ci = {1, 6, 50, "app", false, {}}` within raised limits adds
  the following, and nothing else changes:
  - a server;
  - a tunnel;
  - `ssh-ci`;
  - an Access app;
  - 3 alarms;
  - membership of `internal` only.
- `routes_and_access`: the five hostnames and services of data-model.md; the Access apps are
  `ssh-app`, `ssh-workers` and `grafana`; the CI policy is on the two `ssh-*` apps only.
- `monitors_paused`: two monitors (apex, staging), both paused by default; `sites_monitored = true`
  unpauses them.
- `no_secret_in_boot_data`: each server's decoded `user_data` contains neither the mock token nor
  the mock service-token secret.
- `tags`: every server has `env = prod`, `stack = prod`, `role = <key>` and
  `managed_by = terra`.

Network tests from spec 003 stay as they are.

## `.github/workflows/plan.yml`

- Job env gains `BETTERUPTIME_API_TOKEN: ${{ secrets.BETTERUPTIME_API_TOKEN }}` (everyday-plan).
- Nothing else: prod is already a detected root with the `allow-destroy` guard.

## `.github/workflows/drift.yml`

- Job env gains `BETTERUPTIME_API_TOKEN`.
- `Report drift` text: the failure line also mentions "an unmanaged tunnel hostname".

## `.github/workflows/apply.yml`

- Env gains `BETTERUPTIME_API_TOKEN` (everyday-apply).
- `timeout-minutes: 90`.
- The `apply` step calls `scripts/capacity-retry.sh` for `prod`; other roots behave as before.
  The script:
  1. applies `tfplan`, keeping the log;
  2. exits 0 on success;
  3. on failure, if the log lacks `Out of host capacity`, or 3 attempts are done, prints the error
     and exits 1;
  4. otherwise sleeps 600 s, re-plans with `-var availability_domain_offset=<n>` (n = 1, 2), and
     checks the new summary against the reviewed counts. It requires 0 to import, adds ≤
     reviewed, changes ≤ reviewed, and every destroy or replace line an `oci_core_instance` "is
     tainted, so must be replaced";
  5. applies the new plan, or refuses with both summaries shown.
- No `-auto-approve` on a fresh plan: every apply is of a saved plan file that passed the check.
- `replace` is allowed for `prod`, but only for addresses matching
  `^module\.tunnel\["[a-z][a-z0-9-]*"\]\.random_bytes\.secret$` or
  `^module\.access\.cloudflare_zero_trust_access_service_token\.ci$` (credential rotation without a
  code change, constitution VII; research R5, R8). Any other prod address is refused. Bootstrap
  keeps its existing rule.

## `.github/workflows/checks.yml`

- The custom-check loop gains `TERRA-OCI-008`.
- A new step runs `scripts/tests/capacity-retry.test.sh`, a plain-bash table of
  (log, summary, reviewed) → expected decision (R7).

## `scripts/run-tests.sh`

- The credential-leak regex gains `BETTERUPTIME_`.

## `.trivy/`

- `checks/instance_hardening.rego`: TERRA-OCI-008, CRITICAL (R15).
- `fixtures/public-exposure/main.tf`: one instance without `assign_public_ip = false` and without
  `are_legacy_imds_endpoints_disabled = true`.

## GitHub secrets (owner)

| Secret | Environments | Source |
|---|---|---|
| `BETTERUPTIME_API_TOKEN` | everyday-plan, everyday-apply | Better Stack team "terra" Uptime token (R12) |

No other new secret. The Cloudflare tokens keep their values (R13).

## `docs/runbook.md` (new entries)

| Entry | What it covers |
|---|---|
| `server-down` | CRITICAL. Check the instance state in the console (read-only); start it from the console only if stopped by OCI, and record it; check Oracle Cloud Agent; reach the server through the tunnel or `bastion-break-glass`. |
| `server-cpu`, `server-memory` | WARNING. Find the process through Grafana or SSH; resize through `servers` (a reboot) within the limits. |
| `tunnel-down` | CRITICAL. `systemctl status cloudflared` through the bastion; at first boot, `cloud-init` logs (the vault read); never put the token in boot data. |
| `tunnel-token-rotate` | Rotating a tunnel token (R5). |
| `access-token-rotate` | WARNING on expiry. Start `apply.yml` with root `prod` and `replace = module.access.cloudflare_zero_trust_access_service_token.ci` (no code change); pons reads the new vault version. |
| `site-down` | CRITICAL. Origin error versus Cloudflare error; check the `app` tunnel and Caddy (pons). |
| `capacity-retry` | What the retry loop did, and what to do when it gives up. |

`drift` and `unmanaged-dns` also gain a note on hostnames owned by prod.

## Proof

`docs/proofs/0004-prod-servers.md` (owner, after apply; FR-023):

- a read-back of both instances (shape, image, sizes, no public IP, legacy IMDS off, tags);
- user_data decoded with no token;
- vault secret list;
- tunnel status connected;
- SSH through Access as the owner on both servers, and with the CI token;
- a test page through both site names;
- uat and dev read rules (policy text);
- the bastion session to a server (spec 003 T048);
- a stopped `cloudflared` raising `tunnel-down`, and a stopped instance raising `server-down`;
- a fresh plan with no changes;
- a drift run that is green.
