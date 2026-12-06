# Brief 8: R2 backups and Pages

## Goal
Give backups an off-cloud home with a different company from the servers, with prod and staging
separated and old backups cleaned up automatically, and serve the company site and blogs from
Cloudflare Pages, all in code, keys included.

## What
- R2 buckets `ai-backups-prod` (kept 30 days) and `ai-backups-staging` (kept 7 days).
- **R2 keys created by bootstrap**, one per bucket and limited to it, delivered to pons through the
  prod secret vault.
- R2 usage alerting through a Cloudflare notification if one covers R2, otherwise a recorded
  exception backed by the cleanup rules.
- Pages projects for the company site and the blogs, with custom domains, in their own module so
  they can be dropped if the provider misbehaves.
- **A Pages-only deploy token** created by bootstrap, for fabrica's CI to deploy by direct upload.
- Better Stack uptime monitors for each new Pages domain.
- Checks after apply:
  - each R2 key is confined to its bucket
  - a test upload expires as expected
  - a hello-world page deploys to its custom domain

**In scope:** everything above.
**Out of scope:** the backup jobs (pons); site content (fabrica).
**Open questions:**
- Which domains the company site and the blogs use, given that `appliedintelligent.com` currently
  routes to the app server.
- The Better Stack monitor count against the free 10.
- Whether the deploy token goes to fabrica directly or through a vault.

## Why
Backups kept with the same provider as the servers fail together with them. Separate prod and
staging keys keep staging from touching prod backups. Keys made by hand would be invisible to
review, drift checks and rotation. Direct-upload deploys keep site releases inside the company's
own CI, with no manual dashboard step.

## Prompt for /specify
Provide off-cloud backup storage on Cloudflare R2, with one store for prod backups kept 30 days and
one for staging kept 7 days, old backups deleted automatically, and usage kept within the free
10 GB with an alert where Cloudflare supports one. Each store gets its own access key confined to
it. Keys are created in code, never by hand, and delivered to the configuration tool through the
prod secret store. Also provide Cloudflare Pages projects for the company site and the blogs on
their custom domains. The sites are deployed by the application repository's own CI using a
deploy-only credential created in code, with no manual connection in the Cloudflare dashboard.
Every new public site domain gets an outside uptime monitor. Checks after apply prove each key is
confined to its store, that old backups expire, and that a test page deploys to its domain. The
cost is zero within the free limits.
