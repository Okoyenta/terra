# Brief 16: Product hostnames and web app projects

## Goal
Give the first product its addresses on the internet, and make adding the next product one small,
reviewed change.

## What
- For each product, four addresses:
  - `<app>-api` and `<app>-api-staging`, public, through the `app` server's tunnel
  - `<app>` and `<app>-staging`, the web apps, served by Cloudflare Pages
- A Pages project for each web app, separate for prod and staging.
- An outside monitor that checks whether the API is healthy, not its front page, and is switched on only
  once the product is live.
- One product entry creates all of it, so nothing is forgotten.
- Deleting a web app project needs the `allow-destroy` label, as for prod.

**In scope:** everything above, for the first product only.
**Out of scope:** the API (pons brief 8); the web app and its releases (fabrica); the company site and
blogs, which stay in spec 008 PR 2b and still wait for their domains.
**Needed by:** pons brief 8 and fabrica's build step 3. Best done after brief 14, which lets monitors
switch on one address at a time.
**Open questions:**
- Which product goes first.
- **The free plan's 10 monitors.** Two are in use and login adds a third. At two per product, the third
  product reaches 9 and the fourth goes over. Recommendation: monitor prod APIs only, and leave staging
  to pons's own monitoring.
- Pages is not built on `main`. A module for it exists on the local branch `008-global-sites-wip`, which
  is well behind `main`. Decide whether to bring that module over or start again.
- Hostnames belong to prod and Pages projects to global, so one product may need two pull requests in a
  set order.
- Whether staging web apps should be public or behind Access. Access would also block testers who are
  not on the owner's list.

## Why
Every product needs the same set of addresses. Doing each by hand would lead to a missing monitor or a
staging address pointing at prod. Building it with one real product keeps it honest, because the next
product tests whether adding one really is a single small change.

## Prompt for /specify
Give our first product its internet addresses in a way that makes the next product a small, reviewed
change. Each product gets a public address for its API in production and another for staging, both
reaching our app server through its existing tunnel, and an address for its web app in production and
another for staging, both served by our static site host from separate projects. Each production API gets
an outside monitor that checks whether the API is healthy, and that can be switched on for one product at
a time once it is live. The total number of monitors must stay within the free plan, with the limit
stated for future products. A web app project cannot be deleted by accident. Done means: both API
addresses reach the app server; a test page published to each web app project appears at its own address
and not at the other; the monitor is silent until switched on and then alerts on failure; no other
address changes; and a trial plan shows that adding a second product takes only one new entry. The API,
the web app's content, the company site and the blogs are not part of this. The cost is zero.
