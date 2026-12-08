# Research: First Prod Servers — app and workers behind Cloudflare

This file resolves every unknown in the plan's Technical Context. Sources are the provider registry
docs, Cloudflare's and Oracle's documentation, and this repository's code (specs 001–003). Items
marked **verify** are settled as decisions here but rest on a provider detail that the first
`plan` or apply confirms. Each has a fallback that needs no spec change.

## R1 — Where the servers list lives

- **Decision**: `variable "servers"` in `stacks/prod/servers.tf`, with prod's two entries as its
  default. The file holds the list and nothing else. The free-allowance guard is a `validation` on
  the same variable that compares totals with `free_ocpus`, `free_memory_gb` and
  `free_storage_gb`. Terraform 1.9 and later allows a validation to read other variables.
- **Rationale**: `*.tfvars` are gitignored (constitution VII: tfvars hold real secret values), and
  spec 003 chose "no tfvars in prod: constants in code, secrets as `TF_VAR_*`". A validation fails
  the plan; a `check` block only warns (constitution II, CLAUDE.md). Tests override `servers` in a
  `run` block to exercise every limit.
- **Alternatives rejected**:
  - a committed `servers.auto.tfvars`, which conflicts with the gitignore rule and its meaning;
  - a `precondition` in the server module, which sees one server and not the totals;
  - a `check` block, which only warns.

## R2 — Shape of a servers entry (FR-001, FR-005, FR-011, SC-009)

- **Decision**: map key = role (`app`, `workers`). Each value is
  `{ ocpus, memory_gb, boot_gb, subnet, db_client, routes }`.
  - `routes` maps a hostname label to `{ service, access }`, where `access` is `public`, `people`
    or `people-and-ci`.
  - Every server also gets `ssh-<role>` → `ssh://localhost:22` with `people-and-ci`, derived
    automatically, so a new entry needs no route to be reachable.
  - `app`: `@` (apex) and `staging` → `http://localhost:80`, public.
  - `workers`: `grafana` → `http://localhost:3000`, people.
- **Rationale**: everything per server (instance, NSG membership, tunnel, hostnames, Access apps,
  alarms, site monitors, tags) derives from one entry (SC-009). `db_client` makes the spec 003
  rule ("a third server joins `internal` only") explicit, with no special-casing of names.
- **Validation** (FR-004), per entry:
  - `ocpus` is a whole number from 1 to 4;
  - `memory_gb` is a whole number from `ocpus` to `64 × ocpus` (A1.Flex allows 1–64 GB per OCPU);
  - `boot_gb` is a whole number from 50 to 200 (OCI refuses a boot volume under 50 GB);
  - `subnet` is `app` or `data`;
  - the key matches `^[a-z][a-z0-9-]{1,20}$`;
  - route labels are `@` or DNS labels; `access` is one of the three values; `service` matches
    `^(http|https|ssh|tcp)://localhost:[0-9]+$`, so a route can never point off the server.

  Each message names the server and the input.

## R3 — Image, shape and availability domain

- **Image**: `data "oci_core_images"` in the server module, with:
  - `operating_system = "Canonical Ubuntu"`, `operating_system_version = "24.04"`;
  - `shape = "VM.Standard.A1.Flex"`;
  - `sort_by = "TIMECREATED"`, `sort_order = "DESC"`;
  - a `filter` on `display_name` matching `^Canonical-Ubuntu-24\.04-aarch64-`, which excludes the
    Minimal variant.

  The module uses `images[0]`, and a `postcondition` fails the plan if the list is empty. No OCID
  is hard-coded.
- **`ignore_changes`**:
  - `source_details[0].source_id`, because a new image never replaces a running server (FR-007);
  - `metadata["user_data"]` and `metadata["ssh_authorized_keys"]`, because boot data and first-boot
    keys apply to new servers only; pons owns keys after first boot (R9);
  - `availability_domain`, so a server created in another AD by a capacity retry (R7) never shows
    as drift.
- **Availability domains**: `data "oci_identity_availability_domains"` in the stack, read against
  the prod compartment. eu-frankfurt-1 has three. The stack passes each server the name at index
  `availability_domain_offset % length(ads)`. The offset defaults to 0, so every server goes to
  AD-1 unless the retry loop moves it.
- **Instance settings**:
  - `create_vnic_details { assign_public_ip = false, skip_source_dest_check = false, nsg_ids }`;
  - `instance_options { are_legacy_imds_endpoints_disabled = true }`;
  - `agent_config` with plugin "Compute Instance Monitoring" ENABLED, which the alarms need (R10);
  - `is_pv_encryption_in_transit_enabled = true`;
  - display name `prod-<role>`;
  - freeform tags `env`, `role`, `stack`, `managed_by = "terra"`.

## R4 — Tunnel token: created without a read, stored in the vault (FR-008)

- **Decision**: the tunnel module creates `random_bytes` (32 bytes) as the tunnel secret and passes
  it as `tunnel_secret` to `cloudflare_zero_trust_tunnel_cloudflared` (`config_src = "cloudflare"`,
  remotely managed). It builds the run token locally as
  `base64encode(jsonencode({ a = account_id, t = tunnel.id, s = secret_base64 }))`, which is the
  token format Cloudflare documents, and writes the token into `oci_vault_secret`
  `server-<role>-tunnel-token` in `prod-vault`. The secret is encrypted with `prod-secrets-key`.
  The token is never an output.
- **Rationale**: the `cloudflare_zero_trust_tunnel_cloudflared_token` data source would call the
  API on every plan. The read-only plan token would then need a right that reveals tunnel
  credentials, and the drift job would fetch a live credential each week. Building the token
  locally keeps plan credentials read-only and credential-blind.
- **verify**: the first apply proves the format, because the tunnel connects (FR-023). If the
  format is ever refused, the fallback is the token data source, with `Cloudflare Tunnel Read`
  added to the plan token and recorded in Complexity Tracking. Skipping refresh for that object in
  plan jobs is not an option (constitution VI).
- **Vault lookup**: the stack finds `prod-vault` with `data "oci_kms_vaults"` (filter
  `display_name`) and `prod-secrets-key` with `data "oci_kms_keys"` (vault management endpoint,
  filter `display_name`). No OCIDs. `terraform-ci` already manages `vaults`, `keys` and
  `secret-family` in `ai:prod`, and `terraform-ci-plan` reads them.

## R5 — First boot: one job, no credential in boot data (FR-009, constitution VIII)

- **Decision**: the cloud-init is a templated shell script (`modules/server/cloud-init.sh.tftpl`).
  Its only inputs are the region and the token secret's OCID, neither of which is a credential.
  It does exactly this:
  1. `apt-get install python3-venv`. It creates a throwaway venv in `/run/terra-boot` and installs
     a pinned `oci` Python SDK there.
  2. It runs a 10-line Python snippet:
     `InstancePrincipalsSecurityTokenSigner` → `SecretsClient.get_secret_bundle(secret_id)`. The
     snippet writes `TUNNEL_TOKEN=<value>` to `/etc/cloudflared/tunnel.env` with mode 0600, owner
     root, then deletes the venv.
  3. It adds Cloudflare's signed apt repository (`pkg.cloudflare.com`) and installs `cloudflared`.
  4. It writes `cloudflared.service`
     (`EnvironmentFile=/etc/cloudflared/tunnel.env`,
     `ExecStart=/usr/bin/cloudflared --no-autoupdate tunnel run`, `Restart=always`), then
     `systemctl enable --now cloudflared`.
  5. It uses `set -euo pipefail` and no `set -x`, so the token never reaches the cloud-init log. On
     failure it retries the vault read 10 times, 30 s apart, then exits non-zero without writing a
     fallback.
- **Why the env file and not `--token` or `cloudflared service install <token>`**: the stock
  installer puts the token on the `ExecStart` line of a unit file. Unit files are world-readable,
  and the token also appears in `ps`. `TUNNEL_TOKEN` from a 0600 env file keeps it root-only.
  `--token-file` exists in recent cloudflared releases, but Cloudflare's reference does not
  document it; the env variable is long-standing and documented.
- **Restart**: systemd re-reads the env file, so the vault is read only at first boot (spec edge
  case).
- **Rotation** (constitution VII: no code change): the owner starts `apply.yml` with root `prod`
  and `replace = module.tunnel["<role>"].random_bytes.secret`. The new secret either updates the
  tunnel in place or replaces it. If it is replaced, the CNAMEs and ingress follow the new id in
  the same apply. The vault secret gets a new version. On the server, pons (or the owner over SSH)
  re-runs the documented fetch and restarts `cloudflared`. Documented in `stacks/prod/README.md`
  "Rotating credentials" and runbook `tunnel-token-rotate`. There is no `time_rotating` and no
  keeper variable. **verify**: whether v5 updates `tunnel_secret` in place or replaces the
  tunnel.
- **Rights**: `prod-servers` (spec 001) already holds `read secret-bundles in compartment ai:prod`.
  uat and dev servers' rules name only `ai:uat` and `ai:dev` (FR-010), so nothing is added.
- **Accepted, already recorded in spec 001**: every prod server can read every prod secret, so
  `app` could read the `workers` token. Constitution VII forbids only cross-environment reads.
  Narrowing would need one dynamic group per server, which spec 001 V3 rejected.
- **Alternatives rejected**:
  - The OCI CLI: about 200 MB, and slower on 1 OCPU, for the same call.
  - Hand-signing requests in bash: fragile.
  - Putting the token in `user_data`: forbidden by VII.
  - The token as a sensitive output copied into pons: the guide's old path; VII now requires the
    vault.

## R6 — Hostnames and the apex record (FR-011, FR-013, FR-014)

- **Prod side**: the tunnel module creates one `cloudflare_dns_record` per route: CNAME
  `<label>.appliedintelligent.com` (or the apex) → `<tunnel_id>.cfargotunnel.com`,
  `proxied = true`, `ttl = 1`. Cloudflare flattens a CNAME at the apex. The ingress config
  (`cloudflare_zero_trust_tunnel_cloudflared_config`) lists each hostname and its service, and
  ends with the catch-all `http_status:404`. The zone id comes from global's `zone_ids` output
  through `terraform_remote_state` (oci backend, key `stacks/global/terraform.tfstate`). This is
  the one allowed direction (constitution IV).
- **Global side**: the apex `a-root` record (A 204.168.176.4, unproxied) is deleted from
  `domain_appliedintelligent_com.tf`. The global plan shows `1 to destroy` in global, where no
  `allow-destroy` guard runs. It is not data-bearing. The record must be gone before prod creates
  the apex CNAME, because Cloudflare refuses a CNAME next to an A record at the same name.
- **Ownership guard**: the dns module gains `records_owned_elsewhere`, a map of fully qualified
  name → owning stack. The unmanaged-record guard skips a live record only when **all** of these
  hold:
  - its name is in the map;
  - its type is `CNAME`;
  - its content matches `^[0-9a-f-]{36}\.cfargotunnel\.com$`.

  Global lists the five prod hostnames (apex, `staging`, `ssh-app`, `ssh-workers`, `grafana`).
  A hand-made A record, or a CNAME to anything else at those names, still fails the guard.
- **Why not read prod's outputs**: constitution IV forbids reading prod. The tunnel id is
  therefore unknowable in global, so the guard matches on shape, not exact content.
- **Order**: global (records owned elsewhere + apex removal) is applied **before** prod. Otherwise
  the first prod apply fails on the apex, and global's next plan fails on four unknown CNAMEs.

## R7 — Out-of-capacity retries (FR-020, US7)

- **Decision**: in `apply.yml`, for root `prod` only, the apply step becomes a loop of at most 3
  attempts, 10 minutes apart:
  1. Attempt 1 applies the saved, count-checked plan.
  2. If the apply fails and its log contains `Out of host capacity`, the job waits 10 minutes,
     then re-plans with `-var availability_domain_offset=<attempt>`, which moves to AD-2 and then
     AD-3.
  3. The new plan is accepted only if it has 0 to import, adds and changes no larger than the
     reviewed counts, and every destroy or replace line reads
     `oci_core_instance.this is tainted, so must be replaced`. A tainted instance is one that a
     failed launch left in state.
  4. The job then applies that plan.
  5. Any other error, or a re-plan outside those bounds, fails at once with the log shown.
- **Rationale**:
  - `ignore_changes = [availability_domain]` (R3) keeps a server made in AD-2 stable afterwards.
  - The bounds mean a retry can only finish the reviewed change, never widen it.
  - The guide asks for 3 tries, 10 minutes apart.
  - The job timeout rises from 60 to 90 minutes.
- **Nothing half-created is lost**: the OCI provider records a launched instance in state (tainted
  if its work request failed), so the next plan replaces it rather than leaving an orphan (US7-3).
- **Test**: `scripts/capacity-retry.sh` holds the classifier and bounds logic as a function of
  (log, plan summary, reviewed counts). `scripts/tests/capacity-retry.test.sh` runs its cases as a
  plain bash table test in `checks.yml`: a capacity error is retried; any other error is not; extra adds
  are refused; a tainted-instance replace is allowed; any other destroy is refused.
- **Alternatives rejected**:
  - The provider's own retry settings (`retry_duration_seconds`): they retry the same AD and hide
    the error.
  - One server per AD fixed in the list: it puts placement into the servers list for a transient
    problem.

## R8 — Access (FR-012, FR-015)

- **Decision**: an `access` module creates the following:
  - Two reusable account-level `cloudflare_zero_trust_access_policy` objects:
    - `prod-people`: `decision = "allow"`, include `email = var.owner_email`;
    - `prod-ci`: `decision = "non_identity"`, include `service_token = <token id>`.
  - One `cloudflare_zero_trust_access_service_token` `prod-ci` (duration `8760h`).
  - Its credentials as `oci_vault_secret` `pons-access-ci`, with content
    `{"client_id","client_secret"}`.
  - A `cloudflare_notification_policy` of type `expiring_service_token_alert`, so an expiring CI
    token warns 7 days ahead and does not silently break deploys.

  The tunnel module creates one `cloudflare_zero_trust_access_application` (`type = "self_hosted"`,
  `destinations = [{ uri = <hostname> }]`, `session_duration = "24h"`) per non-public route. It
  attaches `prod-people`, plus `prod-ci` when `access = "people-and-ci"`. Public routes get no
  application.
- **Rationale**: the v5 provider prefers reusable policies referenced by id. A token rotation
  changes the one `prod-ci` policy, so it reopens nothing (spec edge case). Self-hosted apps are
  what `cloudflared access ssh` uses; browser-rendered SSH is not wanted.
- **Rotation of the CI token** (constitution VII: no code change): `apply.yml` with
  `replace = module.access.cloudflare_zero_trust_access_service_token.ci`. The `prod-ci` policy
  updates in place and the vault secret gets a new version, so nothing reopens.
- **Owner email**: the existing `TF_VAR_alert_email` (sensitive), so plans show
  `(sensitive value)`.
- **CI's SSH key and the owner's**: public keys committed under `stacks/prod/keys/`
  (`owner.pub`, `pons-ci.pub`). They go into `metadata.ssh_authorized_keys` for the `ubuntu` user
  at first boot only (R3). They are not secrets, and the owner supplies them.

## R9 — Boundary with pons for keys and software

- After first boot, pons owns users, SSH keys and `cloudflared` upgrades. terra's
  `ssh_authorized_keys` and `user_data` are ignored after creation (R3), so a pons change never
  shows as drift, and a terra key change never reboots a server. The PR states this as a linked
  pons note.

## R10 — Server alarms (FR-016, FR-019)

- **Decision**: three `oci_monitoring_alarm` objects per server, in the server module, all on
  topic `prod-alerts` (a new `modules/alert-topic` instance in the prod compartment, email to the
  owner):

  | Alarm | Query (namespace `oci_computeagent`) | Pending | Severity | Runbook |
  |---|---|---|---|---|
  | `prod-<role>-down` | `CpuUtilization[1m]{resourceId = "<id>"}.absent()` | PT5M | CRITICAL | `server-down` |
  | `prod-<role>-cpu` | `CpuUtilization[1m]{resourceId = "<id>"}.mean() > 80` | PT15M | WARNING | `server-cpu` |
  | `prod-<role>-memory` | `MemoryUtilization[1m]{resourceId = "<id>"}.mean() > 90` | PT15M | WARNING | `server-memory` |

  `body` names the severity and `docs/runbook.md#<entry>`; `repeat_notification_duration = "PT2H"`
  for CRITICAL. Thresholds are module inputs with defaults (spec assumption: tuned in code later).
- **Why absence**: it fires when the agent stops reporting, which covers a stopped instance, a hung
  kernel or a dead agent. The infrastructure health metric covers only host faults.
- **Needs**: the Compute Instance Monitoring plugin (R3). Ubuntu platform images ship Oracle Cloud
  Agent (**verify** at first apply: metrics appear within 10 minutes). `terraform-ci` already
  manages `alarms`, `metrics` and `ons-family` in `ai:prod`.

## R11 — Tunnel-disconnected alert (FR-017)

- **Decision**: one `cloudflare_notification_policy` per tunnel, in the tunnel module:
  - `alert_type = "tunnel_health_event"`;
  - `filters = { tunnel_id = [id], new_status = ["TUNNEL_STATUS_TYPE_DOWN"] }`;
  - `mechanisms = { email = [{ id = owner_email }] }`;
  - name `[CRITICAL] prod-<role> tunnel down — runbook tunnel-down`.

  Cloudflare policies have no severity field, so severity and runbook go in the name and
  description.
- **verify**: whether `new_status` takes `TUNNEL_STATUS_TYPE_DOWN` or also needs `…_DEGRADED`. The
  registry lists `new_status` and `tunnel_id` as the filters for this type. If the first plan
  rejects the value, the fallback is `tunnel_id` only (alerts on every status change).
- **Wait time**: Cloudflare sends on the status change and has no delay setting; SC-006's
  10 minutes is met.

## R12 — Outside uptime monitors and the Better Stack credential (FR-018, FR-022)

- **Decision**: `modules/uptime-monitor` uses `betteruptime_monitor` (provider
  `BetterStackHQ/better-uptime`). It creates one monitor per public hostname (derived from routes
  with `access = "public"`): `monitor_type = "status"`, `url = "https://<host>/"`,
  `check_frequency = 180`, `email = true`, `paused = !var.sites_monitored`, and
  `pronounceable_name = "CRITICAL site-down <host>"`. That last name carries the severity and
  runbook entry `site-down`. `sites_monitored` is a prod variable, default `false`; the pons
  brief that serves the sites sets it to `true` (FR-022).
- **Credential**: the provider takes a team **Uptime API token** (`BETTERUPTIME_API_TOKEN`).
  Better Stack documents read-only tokens for its Cloud API global tokens, but nothing documents a
  read-only Uptime token that the provider accepts for refresh.
  - **Decision**: the owner creates a dedicated "terra" Uptime token in the Better Stack team. It
    is held as `BETTERUPTIME_API_TOKEN` in **both** `everyday-plan` and `everyday-apply`.
  - Recorded in Complexity Tracking: the plan environment then holds a write credential, confined
    to a free-plan monitoring team with nothing billable or data-bearing.
  - Task: try a read-only token first. If `terraform plan` refreshes with it, plan and drift use
    it and the exception is dropped.
- **Free plan**: 10 monitors; this uses 2.

## R13 — Rights that bootstrap must add

The `cloudflare-token` module looks up permission groups by name, so a wrong name fails the
bootstrap plan.

| Credential | Add | Why |
|---|---|---|
| everyday (write) | `Notifications Write` (account) | tunnel and service-token alerts (R8, R11) |
| global-plan (read; used by every everyday plan and drift) | `Cloudflare Tunnel Read`, `Access: Apps and Policies Read`, `Access: Service Tokens Read`, `Notifications Read` (account) | prod plans refresh tunnels, configs, Access objects and policies. No credential is read (R4). |
| `pons_secret_names` | `pons-access-ci` | pons and CI read the Access service token (FR-015) |

Nothing changes in OCI rights: `terraform-ci` and `terraform-ci-plan` already cover instances,
volumes, alarms, metrics, topics and secrets in `ai:prod`, and `prod-servers` already reads its
own secrets. A policy change to a Cloudflare token updates it in place; the token value and its
GitHub secret do not change (**verify** in the bootstrap plan: `~ update`, not `-/+`).

## R14 — Delivery order and PRs

1. **bootstrap** (R13), applied through `apply.yml` root `bootstrap`.
2. **global**: delete `a-root`, add `records_owned_elsewhere`. Expected plan: `0 to add,
   0 to change, 1 to destroy`.
3. **prod**: the servers, tunnels, Access, alarms and monitors, plus the CI changes (Better Stack
   secret in plan, apply and drift; retry loop; trivy check). Expected plan: about 35 to add.

The order is forced. Prod needs the read rights, the apex must be free, and global must already
accept the prod hostnames. Each PR has one stack, as CLAUDE.md asks.

## R15 — Static checks

- New trivy check **TERRA-OCI-008** `instance-hardening`: every `oci_core_instance` must set
  `create_vnic_details.assign_public_ip = false` (literally) and
  `instance_options.are_legacy_imds_endpoints_disabled = true`. This covers uat and dev, which
  reuse the module. The bad fixture gains an instance with neither setting, and `checks.yml` adds
  the ID to its list.
- `scripts/run-tests.sh` refuses to run if `BETTERUPTIME_*` is set, as it already does for `OCI_*`,
  `CLOUDFLARE_*` and `TF_VAR_*`.

## Sources

- [Cloudflare: tunnel tokens](https://developers.cloudflare.com/tunnel/advanced/tunnel-tokens/)
- [Cloudflare: tunnel run parameters](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/configure-tunnels/run-parameters/)
- [Cloudflare: remote tunnel permissions (token data source)](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/configure-tunnels/remote-tunnel-permissions/)
- [Cloudflare Terraform: alerting (notification policy filters)](https://developers.cloudflare.com/api/terraform/resources/alerting)
- [Cloudflare API: alerting policies](https://developers.cloudflare.com/api/resources/alerting/subresources/policies)
- [Better Stack: Uptime API](https://betterstack.com/docs/uptime/api/getting-started-with-uptime-api/)
- [Better Stack: API tokens](https://betterstack.com/docs/getting-started/integrations/api/)
- [Better Stack: Terraform](https://betterstack.com/docs/uptime/terraform)
- [Oracle: Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/resourceref.htm)
- Build guide sections "Capacity rules", "Server module notes", "Monitoring"; spec 001
  `contracts/vault-secrets.md`; spec 003 research R2 (egress through `internal`).
