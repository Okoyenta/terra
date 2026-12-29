# Brief 18: Sites on any of our domains

## Goal
Let pons put a site online at a subdomain of any domain we have on Cloudflare (pons brief 9) without a
terra change per site: terra does the routing once per domain, and pons decides which name goes where.

## What
- A list of domains in the repository, for example `domains.yaml`. Each entry gets, once:
  - a wildcard record `*.<domain>` pointing to `app`'s tunnel, and a tunnel route sending
    `*.<domain>` to Caddy on `http://localhost:80`;
  - optionally the apex (`<domain>` itself) the same way.
- `appliedintelligent.com` is the first entry. Its existing names (`grafana`, `vscode`, `code`,
  `ssh-*`, the product addresses) keep their own records, which win over the wildcard, and keep their
  Access apps.
- One registry repository for site images rebuilt for arm64 by fabrica (for example `fabrica/sites`),
  readable by the existing fetch-only login, so pons can run them by digest.
- Adding a domain is one entry and one reviewed pull request.
- Static sites published to Cloudflare Pages (pons brief 9, `on: pages`): each needs a Pages project and
  its custom domain, whose record wins over the wildcard. Either terra makes them from a list, or terra
  gives pons's sites workflow a token limited to Pages that makes them per site (a constitution
  amendment here and in pons). Open; decided with pons brief 9.

**In scope:** everything above; a runbook entry for adding a domain; a proof that an unused name on each
domain reaches Caddy and that the existing names are unchanged.
**Out of scope:** buying or moving domains to Cloudflare (the owner); which site answers at which name
(pons brief 9, in Caddy); sites only the team may open, which still need an Access app each; mail
records.
**Needed by:** pons brief 9.
**Open questions:**
- **Adding the zone.** Whether terra creates each new domain's Cloudflare zone, or the owner adds it by
  hand and terra adopts it, as `appliedintelligent.com` was.
- **Certificates.** Cloudflare's free certificate covers a domain and one level of subdomain
  (`*.<domain>`), not deeper names such as `a.b.<domain>`. Sites stay one level deep, or the deeper
  names cost money.
- **Exposure.** Every unused name on the domain now reaches `app`'s Caddy, which answers not-found for
  names it does not know. Whether that is acceptable for `appliedintelligent.com`, or sites there should
  use a separate domain.
- **Monitors.** Whether hosted sites get outside monitors; the free plan has 10 (brief 16 counts them).

## Why
The owner will add more domains to Cloudflare and host sites that are not fabrica products. A terra
change for every site would mean three repositories per site; a wildcard per domain means terra changes
only when a domain is added.

## Prompt for /specify
Let our deployment repository put sites online at any subdomain of our domains on Cloudflare without a
change here for each site. For each domain in one list, every unused subdomain is routed once through the
app server's existing tunnel to its web proxy, and the domain itself can be routed the same way. The
existing addresses keep their own records and their access logins, and win over the wildcard. One
registry repository holds site images rebuilt for our Arm servers, readable by the existing fetch-only
login. Adding a domain is one entry. Done means: an unused subdomain of each listed domain reaches the
app server's proxy over HTTPS; every existing address answers exactly as before; adding a second domain
takes one entry; and the cost is zero.
