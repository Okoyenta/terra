# uat

The throwaway uat stack (spec 005). It builds a copy of prod's network and one server from prod's
own modules, in compartment `ai/uat`, to test a server-level change on a real server before merge.
It holds no Cloudflare provider and reads no other stack's state; it uses only the `terraform-uat`
credential, confined to `ai/uat` and the state store `terraform-state-uat`, so a run from any branch
can never change or read prod. Nothing reads its state.

## What one run owns

- **Network** (`modules/network`): VCN `uat-vcn` 10.20.0.0/16; one private subnet `uat`
  10.20.1.0/24; its own NAT gateway (the tenancy's NAT limit is 3: runbook `uat-nat-limit`); a
  service gateway; the emptied default security list; groups `internal`, `db-client`, `mysql`; a
  closed bastion.
- **Server** (`modules/server`, `servers.tf`): `uat-uat`, 1 core, 6 GB, 50 GB disk (the cap: with app,
  workers and dev at 50 GB each, a run fills the free 200 GB), in `internal` only. Alarms `down`, `cpu`, `memory` go to the low-priority
  `uat-alerts` topic. At first boot it reads `server-uat-tunnel-token` from `uat-vault` and joins
  the permanent uat tunnel.
- Every resource is tagged `env = uat`, `stack = uat`, `created_at`; the server adds `role` and
  `managed_by = terra`.

## What it does not own

The uat tunnel, `ssh-uat.appliedintelligent.com` behind Access, the `uat-ci` service token, the two
uat secrets and the `uat-alerts` topic are permanent and live in `stacks/global/uat.tf`.

## How to use

1. **Create**: Actions, `uat`, "Run workflow", "Use workflow from" your branch, action `create`.
   Starting the run is the approval. It refuses if a uat already exists and says whose.
2. **Handover**: the run summary lists the SSH hostname, private IP, instance, inventory tags,
   compartment and the uat `pons-access-ci` secret id: what pons needs. The commit gets the status
   `uat-tested` = success.
3. **Destroy**: run `uat` with action `destroy`, from any branch. It destroys with the code of the
   commit that created the uat, then checks that `ai/uat` holds no VCN or instance.
4. **Reaper**: `uat-reaper.yml` runs every hour and destroys any uat older than 3 hours, judged by
   OCI's own creation time.

A run is free: it fits the Always Free 4-core, 24 GB and 200 GB allowance alongside prod (spec 005).
See `docs/runbook.md` `uat-test`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| oci | ~> 9.15 |
| time | ~> 0.14 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |
| time | 0.14.2 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| network | ../../modules/network | n/a |
| server | ../../modules/server | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [time_static.created_at](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/static) | resource |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |
| [oci_identity_compartments.ai](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.uat](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_ons_notification_topics.uat_alerts](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/ons_notification_topics) | data source |
| [oci_vault_secrets.access_ci](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/vault_secrets) | data source |
| [oci_vault_secrets.tunnel_token](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/vault_secrets) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the uat compartment ai/uat is found under it by name. | `string` | n/a | yes |
| availability\_domain\_offset | Moves the uat server to the next availability domain. Set only by the capacity retry (spec 004 research R7); leave 0 everywhere else. | `number` | `0` | no |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the uat profile. | `string` | `"DEFAULT"` | no |
| run\_branch | Branch the uat was created from; set by uat.yml from github.ref\_name, shown in the handover and when a second create is refused (FR-002, FR-004). | `string` | `"local"` | no |
| run\_commit | Commit the uat was created from; set by uat.yml from github.sha. Destroy and the reaper check it out, so a uat is destroyed by the code that made it (research R8). | `string` | `"0000000000000000000000000000000000000000"` | no |
| servers | The uat server keyed by role (data-model.md Servers list.key, .ocpus, .memory\_gb, .boot\_gb, .subnet). | <pre>map(object({<br/>    ocpus     = number<br/>    memory_gb = number<br/>    boot_gb   = number<br/>    subnet    = string<br/>  }))</pre> | <pre>{<br/>  "uat": {<br/>    "boot_gb": 50,<br/>    "memory_gb": 6,<br/>    "ocpus": 1,<br/>    "subnet": "uat"<br/>  }<br/>}</pre> | no |
| ssh\_hostname | The SSH hostname of the permanent uat tunnel (global's uat.tf), listed in the handover. An input, because uat reads no other stack's state (FR-007). | `string` | `"ssh-uat.appliedintelligent.com"` | no |
| ssh\_public\_keys | Leave null (normal use): the public keys in stacks/uat/keys/*.pub are used. Tests set it. | `list(string)` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| access\_secret\_id | OCID of pons-access-ci in uat-vault (the uat-ci Access token for ssh-uat); pons reads the value with its own credential. |
| alert\_topic | Where the uat server's alarms go: the low-priority uat-alerts topic (FR-013), never prod-alerts. |
| branch | Branch this uat was created from. |
| commit | Commit this uat was created from; destroy checks it out (research R8). |
| compartment | The compartment pons's inventory reads: name and OCID. |
| created\_at | When this uat was created (informative; the reaper uses OCI's own creation time). |
| instance\_ids | Instance OCID of each uat server, keyed by role. |
| private\_ips | Private IP of each uat server, keyed by role. |
| ssh\_hostname | Where SSH reaches the uat server, through the permanent uat tunnel and Access. |
| tags | Tags pons's dynamic inventory groups by (role is added per server). |
<!-- END_TF_DOCS -->
