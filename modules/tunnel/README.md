# tunnel

One Cloudflare Tunnel for one server (spec 004): the tunnel, its ingress routes (each to a service
on `localhost` only, then a 404 catch-all), a proxied CNAME per hostname, an Access application in
front of every non-public route, and a tunnel-down alert. The run token is built from a secret
Terraform holds and stored only in the environment's vault as `server-<role>-tunnel-token`; no
output carries it. Cloudflare objects have no tags on the free plans, so names, comments and
descriptions carry `managed_by=terra env=… stack=… role=…`.

`wildcards` (spec 017) sends every name of a domain that has no record of its own to one local service,
public, and the domain itself when `apex` is set. The tunnel uses the first rule that matches, so the
order is fixed: exact routes, routed domains, wildcards, the 404.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| cloudflare | >= 5.30 |
| oci | >= 9.0 |
| random | >= 3.7 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |
| oci | 10.1.0 |
| random | 3.9.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_dns_record.apex](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/dns_record) | resource |
| [cloudflare_dns_record.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/dns_record) | resource |
| [cloudflare_dns_record.wildcard](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/dns_record) | resource |
| [cloudflare_notification_policy.down](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/notification_policy) | resource |
| [cloudflare_zero_trust_access_application.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zero_trust_access_application) | resource |
| [cloudflare_zero_trust_tunnel_cloudflared.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zero_trust_tunnel_cloudflared) | resource |
| [cloudflare_zero_trust_tunnel_cloudflared_config.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zero_trust_tunnel_cloudflared_config) | resource |
| [oci_vault_secret.token](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [random_bytes.secret](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/bytes) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| access\_policy\_ids | Ids of the reusable Access policies: people (the owner's email) and ci (the CI service token), from modules/access. | <pre>object({<br/>    people = string<br/>    ci     = string<br/>  })</pre> | n/a | yes |
| account\_id | Cloudflare account that owns the tunnel and the Access applications. | `string` | n/a | yes |
| alert\_email | Address that receives the tunnel-down alert. | `string` | n/a | yes |
| env | Environment: prod, uat or dev. | `string` | n/a | yes |
| role | Role of the server this tunnel belongs to (data-model.md Servers list.key). | `string` | n/a | yes |
| routes | Hostname label (or @ for the zone apex) => local service on this server and who may reach it (data-model.md Route.key (label), Route.service, Route.access). | <pre>map(object({<br/>    service = string<br/>    access  = string<br/>  }))</pre> | n/a | yes |
| tags | Freeform tags for the vault secret; must include `env` and `stack`. Cloudflare objects carry them as a marker string (plan.md gate 10). | `map(string)` | n/a | yes |
| vault | Where the tunnel token is stored: the environment's compartment, vault and master key. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>  })</pre> | n/a | yes |
| zone\_id | Cloudflare zone id the hostnames are created in (from global's zone\_ids). | `string` | n/a | yes |
| zone\_name | The zone's domain name; route labels are joined to it. | `string` | n/a | yes |
| alert\_on\_down | Whether the tunnel-down alert is on. True for every server's own tunnel; false only for a tunnel that is disconnected by design between uses, such as the permanent uat tunnel (spec 005 FR-013, research R11). | `bool` | `true` | no |
| wildcards | Domain => zone id, whether to route the domain itself, and the local service: every name under it without its own record comes here, public (spec 017 data-model.md Tunnel wildcard). Kept apart from routes so its rules always follow the exact ones. | <pre>map(object({<br/>    zone_id = string<br/>    apex    = bool<br/>    service = string<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| access\_app\_ids | Route label => Access application id, for the non-public routes. |
| down\_alert\_id | Id of the tunnel-down notification policy. |
| hostnames | Route label => fully qualified hostname. |
| public\_hostnames | Sorted hostnames with access = public (the sites); each gets an outside uptime monitor. |
| routes | Route label => hostname, service and access, as routed by this tunnel. |
| token\_secret\_id | OCID of the vault secret holding the tunnel token (never the token itself). |
| tunnel\_id | UUID of the tunnel. |
| wildcard\_hostnames | Domain => names routed here for it: *.<domain>, and <domain> itself when routed. Not in public\_hostnames: they get no outside monitor (spec 017 FR-013). |
<!-- END_TF_DOCS -->
