# Contract: what pons and fabrica rely on

Shipped as `docs/pons/hosted-sites.md` and `docs/fabrica/hosted-sites.md`. A change here is a linked change.

## For both

- H1. Any single-label name under a listed, non-retired domain that has no record of its own reaches Caddy on
  `app` at `http://localhost:80`, public, with the original host name.
- H2. A name with any record of its own never reaches Caddy through the wildcard. Exact names win.
- H3. Names are one level deep. `a.b.<domain>` has no certificate.
- H4. Check a new site's name against prod's `hostnames` output, the products list and the domain's records
  first. terra cannot see pons's site names, and a later terra name silently takes one over.

## For pons

- P1. Caddy answers unknown hosts with a not-found page, never another site's content.
- P2. pons alerts on each hosted program's health; terra creates no outside monitor.
- P3. Programs run by digest from `fabrica/sites`, fetched with the existing `pons-registry-fetch` login.
- P4. When the sites file exists, pons publishes its form so the clean-up can protect the digests it names,
  current and previous. Until then the repository is never cleaned.
- P5. Static sites (`on: pages`) wait for a later spec.

## For fabrica

- F1. Rebuilt images go to `fabrica/sites`, arm64 only, with the existing publishing login. Labels name the site
  and version, such as `blog-1.4`, and are never reused.
- F2. Pages projects stay terra's for now: the sites workflow creates none. Names starting with `site-` are
  reserved for the later static sites spec.
