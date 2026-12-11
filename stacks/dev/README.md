# dev

The dev server (spec 010): one Arm server for the owner's coding tools and agents (T3 Code), built
from prod's own modules, in compartment `ai/dev`, with no path to prod. It reads only global's
outputs (the zone id); nothing reads its state. Applied only from `main` by `apply.yml` with the
everyday credential, like prod. Cost: 0 USD within the free allowance.

## What it owns

- **Network** (`modules/network`): VCN `dev-vcn` 10.30.0.0/16; one private subnet `dev`
  10.30.1.0/24; its own NAT gateway and a service gateway; no internet gateway, no peering; the
  emptied default security list; a closed bastion.
- **Server** (`modules/server`, `servers.tf`): `dev-dev`, 1 core, 6 GB, 50 GB disk, in `internal`
  only (never `db-client`). Alarms `down`, `cpu`, `memory` go to the low-priority `dev-alerts`
  topic. At first boot it reads `server-dev-tunnel-token` from `dev-vault` and joins its tunnel.
- **Tunnel and Access** (`modules/tunnel`, `modules/access`): `ssh-dev` (the owner and pons's
  `dev-ci` token), `code.appliedintelligent.com` (T3 Code) and `vscode.appliedintelligent.com` (VS
  Code in the browser, code-server), the last two for the owner only; all behind Cloudflare Access.
  The tunnel has no down alert: it disconnects whenever dev is stopped. `dev-ci`'s credentials are
  `pons-access-ci` in `dev-vault`.
- Every resource is tagged `env = dev`, `stack = dev`; the server adds `role` and
  `managed_by = terra`.

## Start and stop

dev is **stopped by default**. Start and stop it with the `dev` workflow (Actions, `dev`, from
`main`); it is stopped every night at 22:00 UTC. Whether it runs is never configuration: plans,
applies and the drift check never start or stop it. A deliberate stop suppresses the
`dev-dev-down` alarm first. See `docs/runbook.md#dev-power`.

## Handover to pons

Outputs `server_private_ips`, `inventory_tags`, `ssh_hostnames`, `code_hostname`,
`vscode_hostname`, `tunnel_token_secret_ids` and `access_ci_secret_id` (ids only, never a secret).
pons's `dev` role installs the tools and serves T3 Code on 127.0.0.1:3773 and code-server on
127.0.0.1:8080, the ports in `servers.tf`; changing one is a linked pons change. What pons must do:
`docs/pons/dev-role.md`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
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
| network | ../../modules/network | n/a |
| server | ../../modules/server | n/a |
| tunnel | ../../modules/tunnel | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |
| [oci_identity_compartments.ai](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.dev](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_kms_keys.secrets](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_keys) | data source |
| [oci_kms_vaults.dev](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_vaults) | data source |
| [oci_objectstorage_namespace.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/objectstorage_namespace) | data source |
| [terraform_remote_state.global](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | The owner's email: receives dev-alerts, and is the only person Cloudflare Access admits (spec 010 FR-006, FR-015). | `string` | n/a | yes |
| cloudflare\_account\_id | Cloudflare account that owns the dev tunnel, its Access applications and notifications. | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the dev compartment ai/dev is found under it by name. | `string` | n/a | yes |
| availability\_domain\_offset | Moves a new server to the next availability domain. Set only by apply.yml's capacity retry (spec 004 research R7); leave 0 everywhere else. | `number` | `0` | no |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the CI profile. | `string` | `"DEFAULT"` | no |
| servers | The dev server keyed by role (data-model.md Servers list.key, .ocpus, .memory\_gb, .boot\_gb, .subnet, .routes). | <pre>map(object({<br/>    ocpus     = number<br/>    memory_gb = number<br/>    boot_gb   = number<br/>    subnet    = string<br/>    # Hostname label => local service and who may reach it. The server also gets ssh-<role><br/>    # (people and CI) without listing it here.<br/>    routes = optional(map(object({<br/>      service = string<br/>      access  = string<br/>    })), {})<br/>  }))</pre> | <pre>{<br/>  "dev": {<br/>    "boot_gb": 50,<br/>    "memory_gb": 6,<br/>    "ocpus": 1,<br/>    "routes": {<br/>      "code": {<br/>        "access": "people",<br/>        "service": "http://localhost:3773"<br/>      },<br/>      "vscode": {<br/>        "access": "people",<br/>        "service": "http://localhost:8080"<br/>      }<br/>    },<br/>    "subnet": "dev"<br/>  }<br/>}</pre> | no |
| ssh\_public\_keys | Leave null (normal use): the public keys in stacks/dev/keys/*.pub are used. Tests set it. | `list(string)` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| access\_ci\_secret\_id | Vault secret OCID of pons-access-ci in dev-vault, the dev-ci Access token's credentials. |
| alert\_topic\_id | The dev-alerts topic, where the dev server's alarms go (never prod-alerts). |
| code\_hostname | T3 Code's hostname, behind Access for the owner only. |
| compartment\_id | OCID of ai/dev: apply.yml's first-boot stop uses it, and it is the value of the dev-operator environment's DEV\_COMPARTMENT\_ID (runbook dev-power). |
| inventory\_tags | Tags pons's dynamic inventory groups by (role is added per server). |
| server\_ids | Instance OCID of the dev server, by role (dev-power.sh finds it by name; informative). |
| server\_private\_ips | Private IP of the dev server, by role. |
| ssh\_hostnames | Where SSH reaches each dev server, through its tunnel and Access. |
| tunnel\_ids | Cloudflare tunnel id of each dev server, by role: apply.yml waits for it to turn healthy before the first stop (research R2). |
| tunnel\_token\_secret\_ids | Vault secret OCIDs of the tunnel tokens by role (never the tokens). |
| vscode\_hostname | VS Code in the browser (code-server): its hostname, behind Access for the owner only. |
<!-- END_TF_DOCS -->
