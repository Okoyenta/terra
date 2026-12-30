# Contract: the list, modules, wiring and expected plans

## `stacks/domains.yaml`

```yaml
appliedintelligent.com:
  zone_id: 03ae8100378edd2e7c4174de49984350

# A later domain, complete:
# example.com:
#   zone_id: 0123456789abcdef0123456789abcdef
#   apex: true
```

The file's header states the monitor exception (constitution X), the retire rule and the apply order.

## Interfaces

| Module | Change |
|---|---|
| `modules/site-domains` (new) | input `domains` (any); outputs in [data-model.md](../data-model.md). No resources, no providers |
| `modules/products` | names starting with `site-` refused |
| `modules/tunnel` | input `wildcards` (map, default `{}`); output `wildcard_hostnames` |

Each root takes the file's path from a `domains_file` variable, so tests can pass fixtures.

New output: prod `site_domains` (domain => routed names).

## Expected plans

| PR | Root | Expected |
|---|---|---|
| 1 | bootstrap | **no resource changes** |
| 2 | global | no resource changes |
| 3 | prod | adds 1 record and 1 repository; changes `app`'s tunnel configuration in place |
| 3 | global, dev | selected because they use `modules/tunnel`; no changes |
| later domain | bootstrap | changes `everyday` in place (V2) |
| later domain | global | imports the zone, 2 settings and listed records; may update the settings |
| later domain | prod | adds 1 or 2 records; changes the tunnel configuration in place |

Anything destroyed or replaced stops the work.

## Failures the plan must produce

- An unknown attribute, a bad domain or zone id, or a repeated zone id.
- `apex: true` where the apex already has a route or an address record.
- An entry removed while its zone exists.
- A product name starting with `site-`.
- A live wildcard or apex record that does not point to a tunnel, or any other unlisted record.

## Runbook entries

- `domain-add`: prepare the pull request; add the domain at Cloudflare and copy its zone id; list existing
  records with `scripts/cloudflare-inventory.sh`; merge; apply **bootstrap, global, prod**; test once the domain
  is active.
- `domain-retire`: set `retired: true`; the prod plan destroys records, so it needs `allow-destroy`; then delete
  the zone at Cloudflare and remove the entry, if wanted.
