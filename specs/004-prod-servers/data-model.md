# Data Model: First Prod Servers

Entities are Terraform inputs and the cloud objects derived from them. "→" means "derived from".
Research items are cited as R<n>.

## Servers list (`var.servers`, `stacks/prod/servers.tf`)

A map keyed by **role**. This is the only place a server is added, removed or resized (FR-001).

| Field | Type | Rule | prod `app` | prod `workers` |
|---|---|---|---|---|
| key (role) | string | `^[a-z][a-z0-9-]{1,20}$` | `app` | `workers` |
| `ocpus` | number | whole, 1–4 | 1 | 1 |
| `memory_gb` | number | whole, `ocpus` ≤ m ≤ `64 × ocpus` | 6 | 6 |
| `boot_gb` | number | whole, 50–200 (OCI minimum 50) | 50 | 100 |
| `subnet` | string | `app` or `data` | `app` | `data` |
| `db_client` | bool | default `false` | `true` | `true` |
| `routes` | map(object) | see Route | `@`, `staging` | `grafana` |

**Totals guard** (validation on `servers`, FR-003). Each failure message names the limit and the
total:

- `sum(ocpus) ≤ var.free_ocpus`, where `free_ocpus` defaults to 2 and is validated 1–4;
- `sum(memory_gb) ≤ var.free_memory_gb`, where `free_memory_gb` defaults to 12 and is validated
  1–24;
- `sum(boot_gb) ≤ var.free_storage_gb`, where `free_storage_gb` defaults to 200 and is validated
  47–200.

The prod totals are 2 cores, 12 GB and 150 GB.

## Route (field of a servers entry)

| Field | Type | Rule |
|---|---|---|
| key (label) | string | `@` (zone apex) or a DNS label `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$` |
| `service` | string | `^(http\|https\|ssh\|tcp)://localhost:[0-9]+$`, so it only ever points at the server itself |
| `access` | string | `public`, `people` or `people-and-ci` |

Every server also gets one implicit route: `ssh-<role>` → `ssh://localhost:22`, `people-and-ci`.
Hostname = `<label>.appliedintelligent.com`, or `appliedintelligent.com` for `@`. A hostname may
appear on only one server (validation: all hostnames are distinct).

| Server | Hostname | Service | Access |
|---|---|---|---|
| app | `appliedintelligent.com` | `http://localhost:80` | public |
| app | `staging.appliedintelligent.com` | `http://localhost:80` | public |
| app | `ssh-app.appliedintelligent.com` | `ssh://localhost:22` | people-and-ci |
| workers | `grafana.appliedintelligent.com` | `http://localhost:3000` | people |
| workers | `ssh-workers.appliedintelligent.com` | `ssh://localhost:22` | people-and-ci |

## Server (→ entry; `modules/server`)

| Attribute | Value |
|---|---|
| `display_name` | `prod-<role>` (FR-024) |
| shape | `VM.Standard.A1.Flex`, `ocpus`, `memory_in_gbs = memory_gb` |
| image | latest `Canonical-Ubuntu-24.04-aarch64-*`, looked up (R3) |
| boot volume | `boot_gb` |
| availability domain | ADs[`availability_domain_offset` mod count]; ignored after creation (R3, R7) |
| subnet | `subnet_ids[subnet]` |
| NSGs | `internal`, plus `db-client` when `db_client` |
| `assign_public_ip` | `false` (FR-006) |
| legacy IMDS | disabled (FR-006) |
| metadata | `ssh_authorized_keys` (owner and pons-ci public keys), `user_data` = boot script (R5) |
| `ignore_changes` | image `source_id`, `metadata["user_data"]`, `metadata["ssh_authorized_keys"]`, `availability_domain` (FR-007) |
| tags | `env = prod`, `role`, `stack = prod`, `managed_by = terra` |
| identity | member of `prod-servers` dynamic group (spec 001) by compartment |

**Lifecycle**: created once; cores and memory resize in place (a reboot, no replacement). A change
to shape family or boot volume shrink would replace it, which the `allow-destroy` guard blocks.

## Boot data (→ server; `modules/server/cloud-init.sh.tftpl`)

- **Inputs**: `region` and `token_secret_id` only. Neither is a credential (FR-008, SC-003).
- **One job**: fetch the token with the instance principal, write it to the root-only env file,
  then install and start `cloudflared` (R5).
- **Test invariant**: the rendered `user_data` contains no tunnel token, no tunnel secret and no
  service-token secret.

## Tunnel (→ entry; `modules/tunnel`)

| Object | Name / value |
|---|---|
| `random_bytes` | 32 bytes, the tunnel secret (sensitive, state only) |
| `cloudflare_zero_trust_tunnel_cloudflared` | `prod-<role>`, `config_src = "cloudflare"` |
| `cloudflare_zero_trust_tunnel_cloudflared_config` | ingress: one rule per route, then `http_status:404` |
| `cloudflare_dns_record` × routes | CNAME → `<tunnel_id>.cfargotunnel.com`, proxied, ttl 1, comment `managed_by=terra env=prod stack=prod role=<role>` (tag convention, plan.md gate 10) |
| `oci_vault_secret` | `server-<role>-tunnel-token` in `prod-vault`; content = run token (R4) |
| `cloudflare_zero_trust_access_application` × non-public routes | name `prod-<role>-<label>`; self-hosted, `destinations = [hostname]`, policies `prod-people` (+ `prod-ci` for `people-and-ci`) |
| `cloudflare_notification_policy` | `tunnel_health_event` for this tunnel, email to owner, CRITICAL, runbook `tunnel-down`; description carries the tag marker |

## Access (`modules/access`, one per environment)

| Object | Name / value |
|---|---|
| `cloudflare_zero_trust_access_service_token` | `prod-ci`, duration 8760h |
| `cloudflare_zero_trust_access_policy` | `prod-people`: allow, include the owner's email |
| `cloudflare_zero_trust_access_policy` | `prod-ci`: non_identity, include service token `prod-ci` |
| `oci_vault_secret` | `pons-access-ci`: `{"client_id","client_secret"}` (FR-015) |
| `cloudflare_notification_policy` | `expiring_service_token_alert`, WARNING, runbook `access-token-rotate`; description carries the tag marker `managed_by=terra env=prod stack=prod` |

## Alert topic (`modules/alert-topic`, reused)

`prod-alerts` in `ai/prod`, with an email subscription to the owner (confirmed from the email, an
owner step).

## Server alarms (→ server; in `modules/server`)

| Alarm | Severity | Runbook | Condition |
|---|---|---|---|
| `prod-<role>-down` | CRITICAL | `server-down` | no `CpuUtilization` for 5 min |
| `prod-<role>-cpu` | WARNING | `server-cpu` | mean CPU > 80% for 15 min |
| `prod-<role>-memory` | WARNING | `server-memory` | mean memory > 90% for 15 min |

All alarms go to `prod-alerts` and carry the `env`, `role`, `stack` and `managed_by` tags.

## Site monitor (→ public routes; `modules/uptime-monitor`)

| Field | Value |
|---|---|
| url | `https://<hostname>/` |
| type / frequency | `status`, 180 s |
| paused | `!var.sites_monitored`; the variable defaults to `false` (FR-022) |
| name | `CRITICAL site-down <hostname> managed_by=terra env=prod stack=prod role=<role>` (severity, runbook, tag convention) |

## Hostname ownership (global; `modules/dns`)

`records_owned_elsewhere` is a map of hostname → stack (`prod`). The guard ignores a live record
only when all three hold: its name is in the map, its type is CNAME, and its content matches
`^[0-9a-f-]{36}\.cfargotunnel\.com$` (R6). The apex A record `a-root` is removed.

## Counts (expected first prod plan)

| Kind | Count |
|---|---|
| Servers + alarms | 2 + 6 |
| Tunnels: secret bytes, tunnel, config | 6 |
| DNS records | 5 |
| Vault secrets (2 tunnel tokens + 1 Access) | 3 |
| Access apps | 3 |
| Access policies + service token | 3 |
| Cloudflare notification policies (2 tunnel + 1 token expiry) | 3 |
| Topic + subscription | 2 |
| Better Stack monitors | 2 |
| **Total** | **35 to add, 0 to change, 0 to destroy** |

The exact counts are taken from the PR plan.
