# Contract: new and changed modules

Every module follows these rules:

- It configures no providers.
- It takes `env` and `tags`, and adds `managed_by = "terra"` itself.
- Every variable is typed, described and validated where a mistake is costly (constitution V).
- It has a terraform-docs README and plan-and-mock tests in `tests/`.

## `modules/server` (new; reused unchanged by uat and dev)

| Input | Type | Validation |
|---|---|---|
| `env` | string | `prod`, `uat` or `dev` |
| `role` | string | `^[a-z][a-z0-9-]{1,20}$` |
| `compartment_id` | string | starts `ocid1.compartment.` |
| `availability_domain` | string | non-empty |
| `ocpus` | number | whole, 1–4 |
| `memory_gb` | number | whole, `ocpus`–`64 × ocpus` |
| `boot_gb` | number | whole, 47–200 |
| `subnet_id` | string | starts `ocid1.subnet.` |
| `nsg_ids` | list(string) | 1–5 items |
| `ssh_public_keys` | list(string) | ≥ 1; each starts `ssh-ed25519 ` or `ssh-rsa `; none contains `PRIVATE KEY` |
| `region` | string | region pattern |
| `token_secret_id` | string | starts `ocid1.vaultsecret.` |
| `alarm_topic_id` | string | starts `ocid1.onstopic.` |
| `alarm_thresholds` | object({cpu_percent = 80, memory_percent = 90}) | 1–100 |
| `tags` | map(string) | contains `env` and `stack` |

**Creates**: `oci_core_instance.this` and `oci_monitoring_alarm.this["down"|"cpu"|"memory"]`.
**Reads**: `data.oci_core_images.ubuntu_arm`.

| Output | Value |
|---|---|
| `id` | instance OCID |
| `private_ip` | primary VNIC private IP |
| `name` | `<env>-<role>` |
| `role` | role |
| `alarm_ids` | map kind → alarm OCID |

The module never outputs `public_ip`, unlike the guide; there is none.

**Tests** (`tests/server.tftest.hcl`):

- the shape is A1.Flex;
- the image filter is Ubuntu 24.04 aarch64, not Minimal;
- `assign_public_ip == false`;
- legacy IMDS is disabled;
- the tags are present and `managed_by == "terra"`;
- the display name is `<env>-<role>`;
- the decoded `user_data` holds the secret OCID and the region, and does not hold the mock token
  value;
- the boot script installs only `cloudflared` (no other `apt-get install` target except
  `python3-venv`);
- three alarms, each with a severity and `docs/runbook.md#` in its body;
- invalid `ocpus`, `memory_gb`, `boot_gb` and `ssh_public_keys` values are rejected
  (`expect_failures`).

## `modules/tunnel` (new)

| Input | Type | Validation |
|---|---|---|
| `env`, `role` | string | as above |
| `account_id` | string | 32 hex |
| `zone_id` | string | 32 hex |
| `zone_name` | string | domain |
| `routes` | map(object({service, access})) | label, service and access rules of data-model.md |
| `access_policy_ids` | object({people = string, ci = string}) | non-empty |
| `vault` | object({compartment_id, vault_id, key_id}) | OCID prefixes |
| `alert_email` | string, sensitive | email |
| `tags` | map(string) | `env`, `stack` |

**Creates**:

- `random_bytes.secret` and `cloudflare_zero_trust_tunnel_cloudflared.this`;
- `cloudflare_zero_trust_tunnel_cloudflared_config.this`;
- `cloudflare_dns_record.this[label]`;
- `oci_vault_secret.token` (`server-<role>-tunnel-token`);
- `cloudflare_zero_trust_access_application.this[label]` for non-public routes;
- `cloudflare_notification_policy.down`.

| Output | Value |
|---|---|
| `tunnel_id` | tunnel UUID |
| `token_secret_id` | vault secret OCID (never the token) |
| `hostnames` | map label → FQDN |
| `public_hostnames` | list of FQDNs with `access = "public"` |
| `access_app_ids` | map label → app id |

**Tests**:

- the ingress is the routes in order, then the `http_status:404` catch-all;
- every CNAME targets `<tunnel_id>.cfargotunnel.com` and is proxied;
- public routes have no Access app;
- `people` routes have only the people policy, and `people-and-ci` routes have both;
- the token is written only to the vault secret;
- no output is the token;
- a route whose service is not `localhost` is rejected.

## `modules/access` (new)

| Input | Type | Validation |
|---|---|---|
| `env` | string | as above |
| `account_id` | string | 32 hex |
| `owner_email` | string, sensitive | email |
| `service_token_duration` | string | default `8760h`; `^[0-9]+h$` |
| `vault` | object({compartment_id, vault_id, key_id}) | OCID prefixes |
| `tags` | map(string) | `env`, `stack` |

**Creates**: `cloudflare_zero_trust_access_service_token.ci`,
`cloudflare_zero_trust_access_policy.people`, `cloudflare_zero_trust_access_policy.ci`,
`oci_vault_secret.ci` (`pons-access-ci`) and `cloudflare_notification_policy.token_expiry`.

| Output | Value |
|---|---|
| `policy_ids` | `{ people, ci }` |
| `ci_client_id` | service token client id (not secret) |
| `ci_secret_id` | vault secret OCID |

**Tests**:

- the people policy includes only the given email;
- the CI policy is `non_identity` and includes only the service token;
- the client secret appears only in the vault secret, never in an output.

## `modules/uptime-monitor` (new)

| Input | Type | Validation |
|---|---|---|
| `hostnames` | list(string) | FQDNs, distinct |
| `enabled` | bool | none |
| `severity` | string | `CRITICAL` or `WARNING`, default `CRITICAL` |
| `runbook_entry` | string | default `site-down` |

**Creates**: `betteruptime_monitor.this[hostname]`. **Outputs**: `monitor_ids`.

**Tests**:

- one monitor per hostname;
- `paused == !enabled`;
- the URL is `https://<host>/`;
- the name carries the severity and runbook entry.

## `modules/alert-topic` (unchanged)

The prod stack reuses it as `prod-alerts`.

## `modules/dns` (changed)

- **New input** `records_owned_elsewhere`: map(string), hostname → owning stack, default `{}`.
  Validation: values in `["prod", "uat", "dev"]`, keys are lower-case FQDNs inside `zone_name`.
- **Guard change**: a live record is not unmanaged when its name is a key of
  `records_owned_elsewhere`, its type is `CNAME` and its content matches
  `^[0-9a-f-]{36}\.cfargotunnel\.com$`.
- **Tests**:
  - a tunnel CNAME at an owned name passes;
  - an A record at an owned name still fails;
  - a CNAME to another target at an owned name still fails;
  - a tunnel CNAME at a name that is not owned still fails.
