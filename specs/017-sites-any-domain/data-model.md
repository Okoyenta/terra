# Data Model: Sites on Any Domain

## Domain entry (`stacks/domains.yaml`)

Key: the domain, lower case. `yamldecode` may not report a repeated key, so a test scans the file's
top-level keys for repeats.

| Attribute | Type | Default | Rule |
|---|---|---|---|
| `zone_id` | string | required | 32 lower-case hex characters; unique across entries |
| `apex` | bool | `false` | `true` routes the domain itself to the web proxy. Refused if an exact route or an A, AAAA or CNAME record already holds it |
| `retired` | bool | `false` | `true` removes the routes; the zone stays |
| `records` | map | `{}` | Existing records to adopt: `modules/dns` record attributes plus `id` |
| `registration` | object | none | `auto_renew`, `locked`, `privacy_mode`; omitted = registered elsewhere, not checked |

Any other attribute fails the plan. The list must not be empty.

`appliedintelligent.com` has `zone_id` only. Its records stay in `domain_appliedintelligent_com.tf`, and its
apex stays an exact route of `app` in `servers.tf`.

**States**: absent → listed (adopted and routed) → retired (adopted, not routed). Listed or retired → absent is
refused while the zone exists. After the owner deletes the zone at Cloudflare, the entry can go.

## Derived values (`modules/site-domains` outputs)

| Output | Content | Used by |
|---|---|---|
| `domains` | entries with defaults filled in | global |
| `zone_ids` | every zone id, sorted | bootstrap: everyday |
| `wildcards` | non-retired: domain => `{ zone_id, apex }` | prod |
| `accepted_names` | domain => `*.<domain>`, plus the apex if routed; retired included | global |

## Tunnel wildcard (`modules/tunnel` input `wildcards`)

`domain => { zone_id, apex, service }`. `service` follows the same localhost rule as `routes`. Produces one
proxied CNAME `*.<domain>`, one for `<domain>` when `apex`, and the matching ingress rules.

**Ingress order (invariant)**: exact routes, apexes, wildcards, `http_status:404`.

## Site image repository

`fabrica/sites`, private, in the registry's app list. Held by the clean-up: never deleted from until the linked
pons change.
