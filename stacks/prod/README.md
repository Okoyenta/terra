# prod

The production stack (spec 003 onwards). It only calls modules; nothing reads its state
(constitution IV). Applied only through `apply.yml` (root `prod`) after the owner reviews the PR
plan; a plan that destroys or replaces anything needs the `allow-destroy` label.

## What it owns

- **Network** (`modules/network`): VCN `prod-vcn` 10.10.0.0/16 in compartment `ai/prod`; subnets
  `prod-app` 10.10.1.0/24 and `prod-data` 10.10.2.0/24; the region's only NAT gateway; a service
  gateway; the emptied default security list; security groups `internal`, `db-client`, `mysql`;
  the closed break-glass bastion `prodbastion`.

- **Servers** (spec 004; `servers.tf`, the only place a server is added, removed or resized):
  `prod-app` (1 core, 6 GB, 50 GB disk, app subnet) and `prod-workers` (1 core, 6 GB, 50 GB, data
  subnet), Arm `VM.Standard.A1.Flex`, Ubuntu 24.04, no public IP, legacy metadata endpoint off,
  both in `internal` and `db-client`. A `validation` refuses totals over `free_ocpus` (2),
  `free_memory_gb` (12) and `free_storage_gb` (200). Each has alarms `down` (CRITICAL), `cpu` and
  `memory` (WARNING) to the `prod-alerts` topic (`modules/server`).
- **Tunnels and hostnames** (`modules/tunnel`): one tunnel per server; its token is stored only in
  the vault (`server-<role>-tunnel-token`) and read by the server at first boot. Hostnames on
  appliedintelligent.com: the apex, `staging` and `auth` (public, app server), `auth-admin` (owner
  only, app server; spec 014), `ssh-app`, `ssh-workers` (owner and CI) and `grafana` (owner, workers
  server). Each tunnel has a tunnel-down alert.
- **Sites on any domain** (`modules/site-domains`, `site-domains.tf`, spec 017): for each domain in
  `../domains.yaml` (shared with bootstrap and global), `*.<domain>` on the `app` tunnel, public, to
  Caddy, and the domain itself if `apex` is set. Exact names always win. No outside monitor. Output
  `site_domains` for pons. Adding a domain is one entry (docs/runbook.md#domain-add).
- **Access** (`modules/access`): policies `prod-people` (the owner's email) and `prod-ci` (service
  token `prod-ci`, credentials in the vault as `pons-access-ci`, with an expiry alert).
- **Site monitors** (`modules/uptime-monitor`): Better Stack checks of the public addresses (the
  apex and `staging` for a success status; `auth` for `"UP"` on Keycloak's `/health/ready`, runbook
  `sign-in-down`; each product's production API for `"status":"ok"` on `/health`, runbook `api-down`).
  Each is paused until its own key in `site_monitors_enabled` is true (spec 014).
- **Product APIs** (`modules/products`, `products.tf`, spec 016): for each entry in
  `../products.yaml` (shared with global), `<p>-api` and `<p>-api-staging` on the `app` tunnel,
  public, to Caddy, and one paused monitor of `<p>-api`. Output `product_apis` for pons. The plan fails
  when a product label is a server route, or when monitors would exceed Better Stack's free 10
  (`betterstack_free_monitors`, with `betterstack_monitors_elsewhere` reserved). Adding a product is one
  entry (docs/runbook.md#product-add).

The public SSH keys every server accepts are the files in `keys/*.pub`. The database joins in a
later brief. Cost: 0 USD a month (2 cores, 12 GB, 150 of 200 GB; all else on free plans).

## Rotating credentials

Two credentials rotate without a code change: start `apply.yml` with root `prod`, the counts from
the plan it shows, and one of these as `replace` (no other prod address is accepted):

| Credential | `replace` | Then |
| --- | --- | --- |
| A server's tunnel token | `module.tunnel["<role>"].random_bytes.secret` | The tunnel is recreated and the vault secret `server-<role>-tunnel-token` updated; the server is disconnected until its token is re-read (runbook `tunnel-token-rotate`). |
| The CI Access token | `module.access.cloudflare_zero_trust_access_service_token.ci` | The vault secret `pons-access-ci` gets a new version; pons reads it on its next run (runbook `access-token-rotate`). |

Read the plan before typing its counts: it must touch only that credential and what derives from it
(tunnel config, DNS records and the tunnel alert for a tunnel token; the CI policy and the vault
secret for the Access token). The instances are never replaced.

`replace` also accepts one server instance, `module.server["<role>"].oci_core_instance.this`, for a
change OCI cannot make in place, such as a smaller disk. That destroys the server and everything on
its disk: follow runbook `server-replace` (back up first).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| betteruptime | ~> 0.22 |
| cloudflare | ~> 5.30 |
| oci | ~> 9.15 |
| random | ~> 3.9 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |
| terraform | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| access | ../../modules/access | n/a |
| alerts | ../../modules/alert-topic | n/a |
| backup\_heartbeat | ../../modules/heartbeat | n/a |
| mail\_alarms | ../../modules/mail-alarms | n/a |
| media | ../../modules/storage | n/a |
| monitoring\_heartbeat | ../../modules/heartbeat | n/a |
| mysql | ../../modules/mysql | n/a |
| network | ../../modules/network | n/a |
| products | ../../modules/products | n/a |
| registry | ../../modules/registry | n/a |
| server | ../../modules/server | n/a |
| site\_domains | ../../modules/site-domains | n/a |
| site\_monitors | ../../modules/uptime-monitor | n/a |
| tunnel | ../../modules/tunnel | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |
| [oci_identity_compartments.ai](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.prod](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_kms_keys.secrets](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_keys) | data source |
| [oci_kms_vaults.prod](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_vaults) | data source |
| [oci_objectstorage_namespace.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/objectstorage_namespace) | data source |
| [oci_vault_secrets.registry_fetch](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/vault_secrets) | data source |
| [terraform_remote_state.global](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | The owner's email: receives alarms and alerts, and is the only person Cloudflare Access admits (spec 004 assumptions). | `string` | n/a | yes |
| cloudflare\_account\_id | Cloudflare account that owns the tunnels, Access applications and notifications. | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the prod compartment ai/prod is found under it by name. | `string` | n/a | yes |
| availability\_domain\_offset | Moves new servers to the next availability domain. Set only by apply.yml's capacity retry (research R7); leave 0 everywhere else. | `number` | `0` | no |
| backup\_heartbeats\_enabled | One switch per backup check, by key (mysql\_prod, mysql\_staging, postgres\_prod, postgres\_staging, settings\_export, restore\_drill; spec 013). A key left out is off (paused) until that job sends signals; switching one on changes only that check's paused state, in place: its address stays the same, so pons needs no change. | `map(bool)` | `{}` | no |
| betterstack\_free\_heartbeats | Heartbeats included in Better Stack's free plan. The plan fails if prod's heartbeats (monitoring plus backups) exceed it (spec 013 FR-015). | `number` | `10` | no |
| betterstack\_free\_monitors | Monitors included in Better Stack's free plan (data-model.md Monitor budget.betterstack\_free\_monitors). The plan fails if prod's site and product monitors plus betterstack\_monitors\_elsewhere exceed it (spec 016 FR-010, research R8). | `number` | `10` | no |
| betterstack\_monitors\_elsewhere | Better Stack monitors prod cannot see, counted against the free plan (data-model.md Monitor budget.betterstack\_monitors\_elsewhere): 3 reserved for the company site and two blogs (spec 008 PR 2b, global). | `number` | `3` | no |
| domains\_file | Path, relative to this stack, of the domains list shared with bootstrap and global (spec 017 research R1). Leave the default; tests set fixtures. | `string` | `"../domains.yaml"` | no |
| free\_memory\_gb | Free Arm memory in GB across prod servers (constitution II). Raise only after an invoice confirms a larger free allowance. | `number` | `12` | no |
| free\_ocpus | Free Arm cores across prod servers (constitution II). Raise only after an invoice confirms a larger free allowance. | `number` | `2` | no |
| free\_storage\_gb | Free boot and block volume GB across always-on servers (constitution II). | `number` | `200` | no |
| monitoring\_heartbeat\_enabled | Turns the outside heartbeat of prod's monitoring on. False (paused) until pons's Alertmanager sends signals; PR 3 of spec 009 sets it. Changes only the heartbeat's paused state, in place: its address stays the same, so pons needs no change. | `bool` | `false` | no |
| mysql\_maintenance\_window\_start | Weekly start of the main database's 2-hour maintenance window, UTC, as '<day> <HH:MM>' in lower case. sun 05:00 is 06:00 in Lagos and Saturday night in the US (spec 006 clarification, FR-008). Runbook mysql-maintenance. | `string` | `"sun 05:00"` | no |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the CI profile. | `string` | `"DEFAULT"` | no |
| products\_file | Path, relative to this stack, of the products list shared with global (spec 016 research R1). Leave the default; tests set fixtures. | `string` | `"../products.yaml"` | no |
| servers | Servers keyed by role (data-model.md Servers list.key, .ocpus, .memory\_gb, .boot\_gb, .subnet, .db\_client, .routes). | <pre>map(object({<br/>    ocpus     = number<br/>    memory_gb = number<br/>    boot_gb   = number<br/>    subnet    = string<br/>    db_client = optional(bool, false)<br/>    # Hostname label (@ = the zone apex) => local service and who may reach it. Every server also<br/>    # gets ssh-<role> (people and CI) without listing it here. A public route gets an outside<br/>    # monitor; `monitor` sets the page it checks, the text it expects and its runbook entry<br/>    # (spec 014 research R4; modules/uptime-monitor). Without it: a success status from /.<br/>    routes = optional(map(object({<br/>      service = string<br/>      access  = string<br/>      monitor = optional(object({<br/>        path          = optional(string)<br/>        keyword       = optional(string)<br/>        runbook_entry = optional(string)<br/>      }))<br/>    })), {})<br/>  }))</pre> | <pre>{<br/>  "app": {<br/>    "boot_gb": 50,<br/>    "db_client": true,<br/>    "memory_gb": 6,<br/>    "ocpus": 1,<br/>    "routes": {<br/>      "@": {<br/>        "access": "public",<br/>        "service": "http://localhost:80"<br/>      },<br/>      "auth": {<br/>        "access": "public",<br/>        "monitor": {<br/>          "keyword": "\"UP\"",<br/>          "path": "/health/ready",<br/>          "runbook_entry": "sign-in-down"<br/>        },<br/>        "service": "http://localhost:80"<br/>      },<br/>      "auth-admin": {<br/>        "access": "people",<br/>        "service": "http://localhost:80"<br/>      },<br/>      "staging": {<br/>        "access": "public",<br/>        "service": "http://localhost:80"<br/>      }<br/>    },<br/>    "subnet": "app"<br/>  },<br/>  "workers": {<br/>    "boot_gb": 50,<br/>    "db_client": true,<br/>    "memory_gb": 6,<br/>    "ocpus": 1,<br/>    "routes": {<br/>      "grafana": {<br/>        "access": "people",<br/>        "service": "http://localhost:3000"<br/>      }<br/>    },<br/>    "subnet": "data"<br/>  }<br/>}</pre> | no |
| site\_monitors\_enabled | Full hostname => true to switch that public address's outside monitor on. Missing = off (paused). Each address is switched on by itself once it serves, in a one-line PR (spec 014 FR-008); a key that is not a monitored address fails the plan. Replaced sites\_monitored (spec 004 FR-022). | `map(bool)` | <pre>{<br/>  "appliedintelligent.com": true,<br/>  "staging.appliedintelligent.com": true<br/>}</pre> | no |
| ssh\_public\_keys | Leave null (normal use): the public keys in stacks/prod/keys/*.pub are used. Tests set it. | `list(string)` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| access\_ci\_client\_id | Client id of the CI Access service token (not secret). |
| access\_ci\_secret\_id | Vault secret OCID of pons-access-ci, the CI Access service token's credentials. |
| alert\_topic\_id | OCID of the prod-alerts notification topic. |
| backup\_heartbeat\_secret\_ids | Vault secret ids of the backup heartbeat addresses (pons-betterstack-*, JSON {"url"}), by job; pons reads the values with its own credential (spec 013). |
| bastion\_client\_cidrs | Addresses currently allowed to open a prod bastion session. |
| bastion\_id | OCID of the prod break-glass bastion. |
| hostnames | Hostnames by role, then route label. |
| media\_buckets | Media bucket per app environment: { prod = "ai-media-prod", staging = "ai-media-staging" }. |
| media\_s3\_endpoint | S3-compatible endpoint of the media buckets (path-style addressing, signing region = the region id). |
| monitoring\_heartbeat\_secret\_id | Vault secret id of the outside heartbeat address (pons-betterstack-heartbeat, JSON {"url"}); pons reads the value with its own credential (spec 009). |
| mysql\_admin\_secret\_id | OCID of the prod vault secret pons-mysql-admin; pons reads the value with its own credential. |
| mysql\_endpoint | Private address and port of the main database, for pons (apps, Keycloak, Kill Bill). |
| mysql\_id | OCID of the main database's DB system (proofs; pons's mysqld\_exporter). |
| nat\_gateway\_id | OCID of the prod NAT gateway. |
| nsg\_ids | Prod network security group OCIDs by key (internal, db-client, mysql). |
| object\_storage\_namespace | The tenancy's Object Storage namespace. |
| product\_apis | Product => { production, staging, monitor = { url, keyword } }: the API hostnames on the app tunnel and the production API's outside check. |
| registry\_fetch\_secret\_id | OCID of the prod vault secret pons-registry-fetch (registry login, fetch only); never the token. |
| registry\_host | Registry host for login and fetch (docs/pons/image-registry.md). |
| registry\_repositories | Full repository path per app: <namespace>/fabrica/<app>. |
| server\_ids | Server OCIDs by role. |
| server\_private\_ips | Private IP of each server, by role. |
| service\_gateway\_id | OCID of the prod service gateway. |
| site\_domains | Domain => names routed to the web proxy on app: *.<domain>, and <domain> itself when routed. A name with its own record is not among them. |
| subnet\_ids | Prod subnet OCIDs by name (app, data). |
| tunnel\_ids | Cloudflare tunnel UUIDs by role. |
| tunnel\_token\_secret\_ids | Vault secret OCIDs of the tunnel tokens by role (never the tokens). |
| vcn\_cidr | IPv4 range of the prod network. |
| vcn\_id | OCID of the prod network. |
<!-- END_TF_DOCS -->
