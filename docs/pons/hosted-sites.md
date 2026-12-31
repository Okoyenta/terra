# Hosted sites: what terra gives pons

Spec 017 (`specs/017-sites-any-domain`), for pons brief 9. Changing this is a linked change in both
repositories.

## What terra provides

For every domain in `stacks/domains.yaml` that is not retired (prod's output `site_domains` lists the
names):

- `*.<domain>`, and `<domain>` itself when its entry says `apex: true`, reach Caddy on `app` at
  `http://localhost:80` through the `prod-app` tunnel, open to anyone, over HTTPS, with the original host
  name. A new site needs no terra change.
- **A name with any record of its own never comes through the wildcard.** Exact names win, and protected
  ones keep their Access login. A name that holds only a mail or text record, such as `alerts`, does not
  answer as a website at all.
- **Names are one level deep.** `blog.<domain>` works; `a.b.<domain>` has no certificate.
- The private repository `fabrica/sites` for site images, fetched with the login pons already has
  ([image-registry.md](image-registry.md)).

## What pons must do

| # | Contract |
|---|---|
| P1 | Caddy answers a host name it does not know with a not-found page, never with another site's content. Unknown names now arrive from anyone, scanners included. |
| P2 | Before using a name, check it is free: prod's outputs `hostnames` and `product_apis`, `stacks/products.yaml`, and the domain's records. terra cannot see pons's site names, so a terra name added later silently takes one over. |
| P3 | Alert on each hosted program's health from inside. terra creates no outside monitor for hosted sites (constitution X exception, `stacks/domains.yaml`). |
| P4 | Run site images from `fabrica/sites` by fingerprint only. |
| P5 | When pons's sites file exists, publish its form, so the clean-up can protect the fingerprints it names, now and before the last change. Until then terra never deletes anything from `fabrica/sites`. |
| P6 | Static sites (`on: pages`, pons spec 009): their names arrive at Caddy like any other, and Caddy forwards each to one fixed upload in a Pages project `site-<name>`. pons holds no Pages credential; fabrica's workflow `hosted-sites` makes and deletes these projects. terra manages none of them and never names a project `site-*`. |
