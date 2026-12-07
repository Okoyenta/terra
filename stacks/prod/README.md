# prod

The production stack (spec 003 onwards). It only calls modules; nothing reads its state
(constitution IV). Applied only through `apply.yml` (root `prod`) after the owner reviews the PR
plan; a plan that destroys or replaces anything needs the `allow-destroy` label.

## What it owns

- **Network** (`modules/network`): VCN `prod-vcn` 10.10.0.0/16 in compartment `ai/prod`; subnets
  `prod-app` 10.10.1.0/24 and `prod-data` 10.10.2.0/24; the region's only NAT gateway; a service
  gateway; the emptied default security list; security groups `internal`, `db-client`, `mysql`;
  the closed break-glass bastion `prodbastion`.

Servers, tunnels, DNS and the database join in later briefs. Cost: 0 USD a month.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| oci | ~> 9.15 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| network | ../../modules/network | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_compartments.ai](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.prod](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the prod compartment ai/prod is found under it by name. | `string` | n/a | yes |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the CI profile. | `string` | `"DEFAULT"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| bastion\_client\_cidrs | Addresses currently allowed to open a prod bastion session. |
| bastion\_id | OCID of the prod break-glass bastion. |
| nat\_gateway\_id | OCID of the prod NAT gateway. |
| nsg\_ids | Prod network security group OCIDs by key (internal, db-client, mysql). |
| service\_gateway\_id | OCID of the prod service gateway. |
| subnet\_ids | Prod subnet OCIDs by name (app, data). |
| vcn\_cidr | IPv4 range of the prod network. |
| vcn\_id | OCID of the prod network. |
<!-- END_TF_DOCS -->
