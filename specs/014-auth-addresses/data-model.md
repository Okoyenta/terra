# Data Model: Login Addresses (spec 014)

## Route (extended: `servers.<role>.routes.<label>` in `stacks/prod/servers.tf`)

| Field | Type | Rule |
|---|---|---|
| key (label) | string | `@` or a DNS label; unique across servers, including `ssh-<role>` (existing validation) |
| service | string | `http\|https\|ssh\|tcp://localhost:<port>` (existing) |
| access | string | `public`, `people` or `people-and-ci` (existing) |
| monitor | optional object | **New.** Only on `public` routes. If omitted, a public route gets the default site check. |
| monitor.path | string | Starts with `/`; default `/` |
| monitor.keyword | optional string | If set, the monitor is a keyword check |
| monitor.runbook_entry | string | A `docs/runbook.md` anchor; default `site-down` |

New validation: `monitor` may be set only where `access = "public"`. A non-public route gets no
outside monitor; Access answers for it (FR-007).

### New entries in `app`

| Label | Hostname | service | access | monitor |
|---|---|---|---|---|
| `auth` | `auth.appliedintelligent.com` | `http://localhost:80` | `public` | path `/health/ready`, keyword `"UP"`, runbook `sign-in-down` |
| `auth-admin` | `auth-admin.appliedintelligent.com` | `http://localhost:80` | `people` | — |

After the change, prod owns 7 hostnames:
- the apex (`@`), `staging`, `auth` and `auth-admin`, all on the `app` tunnel;
- `ssh-app`, `ssh-workers` and `grafana`.

## Site monitor (`modules/uptime-monitor`, one per public hostname)

| Field | Value |
|---|---|
| url | `https://<hostname><path>` |
| monitor_type | `keyword` if a keyword is set, else `status` |
| required_keyword | the keyword, or unset |
| check_frequency | 180 s |
| email | true |
| paused | `!lookup(enabled, hostname, false)` |
| pronounceable_name | `CRITICAL <runbook_entry> <hostname> managed_by=terra env=prod stack=prod role=<role>` |

| Hostname | Type | Runbook | State after PR 2 |
|---|---|---|---|
| `appliedintelligent.com` | status, `/` | site-down | paused, unchanged |
| `staging.appliedintelligent.com` | status, `/` | site-down | paused, unchanged |
| `auth.appliedintelligent.com` | keyword `"UP"`, `/health/ready` | sign-in-down | paused, new |

## Monitor switches (`site_monitors_enabled`, prod variable → module `enabled`)

- **Type**: `map(bool)`, keyed by full hostname, default `{}`. A missing key means off.
- **Validation** (in the module): every key is a monitored hostname. The error names the unknown keys.
- **States**:
  - Every monitor is created paused.
  - Setting `{"<host>" = true}` unpauses that monitor, in place.
  - Removing the key, or setting it `false`, pauses the monitor again.

## Access application (derived, unchanged module)

`prod-app-auth-admin`:
- self-hosted, destination `auth-admin.appliedintelligent.com`;
- session 24 h;
- policies: `prod-people` (the owner's email) only. No `prod-ci`.
