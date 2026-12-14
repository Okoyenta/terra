# Data Model: Stopped-by-default dev server (spec 010)

## Servers list (`stacks/dev/servers.tf`)

| Field | Type | Value | Validation |
|---|---|---|---|
| key | string | `dev` | exactly one entry, keyed `dev` |
| ocpus | number | 1 | whole, 1–4; total ≤ 1 (cost cap, R8) |
| memory_gb | number | 6 | whole, ocpus–64×ocpus; total ≤ 6 |
| boot_gb | number | 50 | whole, 50–200; total ≤ 50 |
| subnet | string | `dev` | must be `dev` |
| routes | map(object{service, access}) | `code = { service = "http://localhost:3773", access = "people" }` | as the tunnel module; `ssh-dev` is added by the stack (`people-and-ci`) |

## Resources (stack `dev`, compartment `ai/dev`)

| Resource | From | Name | Notes |
|---|---|---|---|
| VCN, subnet, NAT gateway, service gateway, route tables, NSGs, closed bastion | `modules/network` | `dev-vcn`, `dev-dev`, `dev-nat`, … | 10.30.0.0/16, 10.30.1.0/24; no internet gateway |
| Alert topic + owner subscription | `modules/alert-topic` | `dev-alerts` | low priority; subjects carry `dev-` names |
| Access policies, `dev-ci` service token, `pons-access-ci` secret, token expiry alert | `modules/access` | `dev-people`, `dev-ci` | secret in the dev vault |
| Tunnel, routes, DNS records, Access applications, `server-dev-tunnel-token` | `modules/tunnel` (`alert_on_down = false`) | tunnel `dev-dev` | hostnames `ssh-dev`, `code` |
| Instance | `modules/server` | `dev-dev` | `state` never set (R1); A1, Ubuntu 24.04 arm64, no public IP, IMDS v1 off |
| Alarms | `modules/server` | `dev-dev-down`, `dev-dev-cpu`, `dev-dev-memory` | to `dev-alerts`; down suppressed while stopped (R3) |

Tags on every OCI resource: `env = dev`, `stack = dev`, `managed_by = terra`, and `role = dev` on
the server and its alarms.

Not in Terraform (operational, like the running state): the alarm suppressions on `dev-dev-down`,
created and deleted by `scripts/dev-power.sh`.

## Outputs (handover to pons)

| Output | Value |
|---|---|
| `server_private_ips` | `{ dev = "10.30.1.x" }` |
| `inventory_tags` | `{ env = "dev", stack = "dev", managed_by = "terra" }` |
| `ssh_hostnames` | `{ dev = "ssh-dev.appliedintelligent.com" }` |
| `code_hostname` | `code.appliedintelligent.com` (T3 Code) |
| `vscode_hostname` | `vscode.appliedintelligent.com` (VS Code, code-server) |
| `tunnel_token_secret_ids` | `{ dev = <secret OCID> }` (id only) |
| `access_ci_secret_id` | `pons-access-ci` OCID (id only) |
| `alert_topic_id` | `dev-alerts` OCID |

No output carries a credential.

## Rights (bootstrap, PR 1)

| Identity | Added statement(s) |
|---|---|
| `dev-operator` | `read alarms in compartment ai:dev`; the alarm-suppression create/delete right in `ai:dev` (R3, **verify** exact grant) |
| `pons` | `read secret-bundles in compartment ai:dev where target.secret.name = 'pons-access-ci'` (amended by spec 011: moved to `pons-uat-dev`) |

Unchanged: `terraform-ci` / `terraform-ci-plan` already cover `ai:dev`; the `dev-servers` dynamic
group reads only `server-*` in `ai:dev`.

## Running state (not in Terraform)

```text
            create (apply.yml, R2)
                   │
                   ▼
  RUNNING ──first boot done / 20 min── stop ──► STOPPED   (suppression: 89 days, renewed nightly)
     ▲                                               │
     │  start button (suppression: 15 min)           │
     └───────────────────────────────────────────────┘
     │
     └── stop button or 22:00 UTC run ──► STOPPED
```

- Start on `RUNNING`, stop on `STOPPED`: no change, success.
- Any transition failure: run fails, owner notified; state left as OCI reports it.
- An apply never changes the state; a replacement creates a new instance and stops it (R2).
