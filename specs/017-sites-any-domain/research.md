# Research: Sites on Any Domain

Sources: this repository and pons brief 9 (2026-12-30), and Cloudflare's documentation for Pages custom
domains, the Pages domains API and token permissions (read 2026-12-30).

## R1 — One list, one pure module

**Decision**: `stacks/domains.yaml`, decoded and validated by `modules/site-domains` (typed `any`, attribute
names checked, like `modules/products`). Bootstrap, global and prod call it. `changed-roots.sh` plans every
root that reads the file.
**Rationale**: spec 016 proved the pattern. An object type would silently drop a misspelt attribute.
**Alternatives**: a list in global read through its state: bootstrap cannot read it, and prod could not plan a
new domain until global was applied.

Prod takes a domain's zone id from its entry for the same reason: one pull request can then plan all three
roots. Zone ids are already public in this repository.

## R2 — The everyday token's zones follow the list

**Decision**: replace `var.everyday_zone_ids` (secret `TF_VAR_EVERYDAY_ZONE_IDS`) with the list's zone ids,
retired domains included.
**Rationale**: FR-008. Two lists would drift apart. The first plan must show no change to the token, since the
only zone is the same.
**Note**: remove the GitHub secret after the apply. A leftover `TF_VAR_` variable is ignored.

## R3 — Static sites on Pages: a later spec

**Decision**: leave them out (the owner, 2026-12-30). No credential is added.
**Rationale**: Cloudflare documents that adding a domain through the API does not create its DNS record. DNS
permissions are described per zone, and no per-name scope was found, so a workflow that writes records could
also redirect sign-in and mail. fabrica has no sites workflow yet, so nothing would use the credential.
**For the later spec**: try Caddy on `app` forwarding a site's name to its `pages.dev` address. It needs only
the existing `pages-deploy` token, but static sites then depend on `app`, unlike pons brief 9. Untested. A site
that must stay up without `app` can get a record from terra. fabrica's principle XI forbids it to create Pages
projects, so amendments in terra, fabrica and pons come with that spec.

## R4 — Adoption from the entry

**Decision**: `local.domains` becomes the list merged with `domain_appliedintelligent_com.tf`, which keeps its
records and takes `zone_id` from the list. A later domain is fully described by its entry: `zone_id`, optional
`apex`, `records` (with their ids), `registration`. Settings are fixed: always HTTPS, TLS 1.2. The existing
import blocks cover all of it.
**Registration**: a domain registered elsewhere omits `registration`, which records it as an exception like E3.
**Trap**: `modules/domains` fails every global plan while a live zone is not in code. The pull request is
prepared first, and the time between adding the zone and merging is kept short.
**Removal**: zones have `prevent_destroy`, so deleting an entry fails the plan (FR-010). `retired: true` drops
the routes, and keeps the zone, its records and the guard's acceptance, because
global may be planned before prod removes the wildcard.

## R5 — The guard accepts prod's wildcard

**Decision**: `*.<domain>`, and the apex when routed, join `records_owned_elsewhere` as prod's. `modules/dns` is
unchanged: only a CNAME to a tunnel is accepted at those names, and every other unlisted record still fails.

## R6 — The `site-` prefix

**Decision**: `modules/products` refuses names starting with `site-`. `lumen` is unaffected. This keeps
the names free for the later spec.

## R7 — Wildcard routes after every exact name

**Decision**: `modules/tunnel` gains `wildcards`: domain => `{ zone_id, apex, service }`, default `{}`. Ingress
order: existing exact routes (sorted, unchanged), then apexes, then wildcards, then `http_status:404`. The
wildcard and apex records are separate resources keyed by domain.
**Rationale**: the tunnel uses the first match. Labels are sorted, and `*` sorts before letters and `@`, so
adding `*` to `routes` would capture `auth`, `staging`, the product APIs and `ssh-app`. DNS precedence is
Cloudflare's: a name with any record is not covered by the wildcard.
**Monitors**: `site_checks` derives from `routes`, so wildcards add none.
**Exposure**: no Access application is created for a wildcard. Existing ones match exact names.

## R8 — `fabrica/sites` and the clean-up

**Decision**: `sites` joins the registry's app list. `registry-cleanup.sh` gets a fixed list of held
repositories, `fabrica/sites`, whose images are always kept with the reason "held".
**Rationale**: `pons-protected.py` reads one digest per image name, so with many sites in one repository only
the newest 5 and those under 30 days would be safe. pons's sites file does not exist yet, so its form cannot be
read. Deleting nothing satisfies FR-012 now.
**Follow-up**: once pons publishes the file's form, a linked change protects the digests it names and lifts the
hold. Until then `registry-storage.sh` warns at 16 of 20 GiB.

## R9 — Baseline of existing addresses

**Decision**: `scripts/address-baseline.sh` reads names on standard input, requests each in parallel over HTTPS
and prints name, status and redirect host, sorted. The before and after outputs are compared with `diff`.
**Rationale**: SC-002 needs a repeatable check. Redirect paths carry per-request values, so only the host is
kept.
**Seen on 2026-12-30**: Access redirects on `auth-admin`, `grafana`, `code`, `vscode`, `ssh-app`; 200 on the
apex, `staging`, `customer`; 404 on `auth`, `lumen-api`; 522 on `lumen`; `www` and a random name did not answer.

## R10 — Certificates

**Decision**: rely on the free certificate, which covers the domain and one level below. Names must be one
label. A new domain is tested only once Cloudflare shows it active.

## To verify, with fallbacks

| # | Question | When | If not |
|---|---|---|---|
| V1 | Bootstrap's plan shows no change to the everyday token | PR 1 plan | Stop and compare the list with the secret |
| V2 | Adding a zone later updates the token in place, keeping its value | First added domain's plan | The owner copies the new token to GitHub before the global apply |
