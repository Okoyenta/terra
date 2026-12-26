# network

A private network with no way in from the internet (spec 003). Prod uses it now; uat and dev use it
unchanged, with different inputs (constitution V). It creates:

- a VCN with no internet gateway and no peering, and one private subnet per entry in `subnets`
  (public IPs and internet ingress prohibited);
- a NAT gateway for outbound internet, and a service gateway for Oracle services; each subnet has
  its own route table with exactly these two routes;
- takeovers of the cloud's defaults: the default security list (emptied, which removes the
  cloud's SSH-from-anywhere rule), the default route table (empty, unused) and the default DHCP
  options (the VCN resolver, unchanged), so a hand change to any of them is drift;
- three security groups. `internal`: members talk freely, SSH only from the bastion. `db-client`:
  no rules, a marker for database clients. `mysql`: TCP 3306 from `db-client` only;
- a standard bastion named `<env>bastion` (letters and digits only), closed by default, with
  sessions capped at 3 hours. terra never creates a session (runbook `bastion-break-glass`).

Every range input is validated: canonical IPv4, private, /16–/24 for the network and /24–/28 for
subnets, subnets inside the network and not overlapping. Tests in `tests/` prove the rules on a
mocked plan; `.trivy/checks` forbids internet gateways, public IPs, subnets that allow them,
peering and bastion sessions anywhere in the repository.

The region allows one NAT gateway (owner decision, spec 003 research R1): a second network built
with this module fails at apply until uat and dev egress is decided in their own briefs.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 10.1.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_bastion_bastion.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/bastion_bastion) | resource |
| [oci_core_default_dhcp_options.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_default_dhcp_options) | resource |
| [oci_core_default_route_table.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_default_route_table) | resource |
| [oci_core_default_security_list.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_default_security_list) | resource |
| [oci_core_nat_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_nat_gateway) | resource |
| [oci_core_network_security_group.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group) | resource |
| [oci_core_network_security_group_security_rule.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_route_table.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_route_table) | resource |
| [oci_core_security_list.bastion](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_security_list) | resource |
| [oci_core_service_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_service_gateway) | resource |
| [oci_core_subnet.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_subnet) | resource |
| [oci_core_vcn.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_vcn) | resource |
| [oci_core_network_security_group_security_rules.live](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_network_security_group_security_rules) | data source |
| [oci_core_services.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_services) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| bastion\_client\_cidrs | Addresses allowed to open a bastion session (data-model.md Bastion.client\_cidr\_block\_allow\_list). Closed by default with a documentation address (192.0.2.1/32); widened to the owner's /32 by PR only during an incident (runbook bastion-break-glass). | `list(string)` | n/a | yes |
| cidr | IPv4 range of the network, canonical, private, /16 to /24 (data-model.md Network.cidr). prod 10.10.0.0/16, uat 10.20.0.0/16, dev 10.30.0.0/16. | `string` | n/a | yes |
| compartment\_id | OCID of the environment's compartment (ai/<env>), looked up by the stack (data-model.md Network.compartment). | `string` | n/a | yes |
| env | Environment name (prod, uat, dev); used in display names and as the VCN DNS label (data-model.md Network.dns\_label). | `string` | n/a | yes |
| subnets | Private subnets by name (for example app, data). The name is also the DNS label. Each range is canonical, /24 to /28, inside cidr, and overlaps no other (data-model.md Subnet.cidr, Subnet.dns\_label). | <pre>map(object({<br/>    cidr = string<br/>  }))</pre> | n/a | yes |
| tags | Freeform tags for every resource; must include env and stack. managed\_by = terra is added by the module (constitution X). | `map(string)` | n/a | yes |
| bastion\_subnet\_key | Name of the subnet the bastion's private endpoint sits in (data-model.md Bastion.target subnet). | `string` | `"app"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| bastion\_client\_cidrs | Addresses currently allowed to open a bastion session (the placeholder unless an incident is open). |
| bastion\_id | OCID of the break-glass bastion. |
| nat\_gateway\_id | OCID of the NAT gateway. |
| nsg\_ids | Network security group OCIDs by key: internal, db-client, mysql. |
| service\_gateway\_id | OCID of the service gateway. |
| subnet\_ids | Subnet OCIDs by subnet name. |
| vcn\_cidr | IPv4 range of the network. |
| vcn\_id | OCID of the network. |
<!-- END_TF_DOCS -->
