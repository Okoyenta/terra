# Research: Off-cloud Backups and Sites (spec 008)

Sources: the `cloudflare/cloudflare` 5.30.0 provider schema (dumped locally from the pinned
provider), Cloudflare's R2, Pages and Notifications docs (read 2026-12-09), and this repository.
Items marked **verify** are confirmed at the first plan or apply; each has a fallback.

## R1 — Resources for the backup stores

**Decision**: per store, in a new `modules/r2`:

- `cloudflare_r2_bucket`: `name`, `location = "weur"` (closest to the Frankfurt servers; only honoured
  at first creation), `storage_class = "Standard"` (the free tier covers Standard only),
  `jurisdiction` left at `default`;
- `cloudflare_r2_bucket_lifecycle`: one rule over the whole bucket (`conditions.prefix = ""`) with
  `delete_objects_transition` of type `Age` and `abort_multipart_uploads_transition` of type `Age`;
- `cloudflare_r2_bucket_lock`: only when the store has `lock_days`, one `Age` rule over the whole
  bucket;
- `cloudflare_r2_managed_domain` with `enabled = false`: the public `r2.dev` URL is off by default
  ("buckets are never publicly accessible" unless enabled), but declaring it makes a hand change
  show up as drift. **verify** that the resource can be created disabled; fallback: drop it and let
  the proof check the URL is off.

**Units**: both rule types take ages in **seconds** (`max_age`, `max_age_seconds`). The module takes
days and multiplies by 86,400, so a validated input stays readable.

**Alternatives**: custom domains on the stores (rejected: no public access at all, FR-002);
Infrequent Access storage (rejected: not in the free tier, and a 30-day minimum charge).

## R2 — Lock and expiry together on `ai-backups-prod`

**Decision**: lock 30 days, expire 30 days, both counted from upload.

Cloudflare: a lock blocks "overwrites, deletes, completing uploads that started earlier, and
removal by lifecycle rules"; "Bucket lock rules take precedence over lifecycle rules", so an object
is deleted only once the lock is met. A blocked request fails with HTTP 409
`ObjectLockedByBucketPolicy`. Lifecycle deletion "typically" happens within 24 hours of expiry.

So with equal periods the lifecycle run that first sees an object past 30 days deletes it, at most
a day or two late, which SC-004 allows. A validation in the module refuses `lock_days >
expire_days`, which would keep objects past their expiry and grow storage.

**verify** (day-31 proof): the docs do not say outright that the deletion goes ahead once the lock
has passed. If the test backup is still there on day 32, set the prod expiry to 31 days (one input)
and record it in the proof. That PR also amends spec FR-003 and SC-004, as FR-003 says.

**Consequence for pons**: a lock blocks overwrite, so every prod backup needs a unique name (date
and time in the key). A fixed name such as `latest.sql.gz` would fail on its second night with 409.
Stated in the handover contract and the runbook.

**Alternatives**: a longer lock than expiry (rejected: storage grows past 30 days); lock only part
of the bucket by prefix (rejected: the backups are the whole bucket; a prefix would be a hole).

## R3 — The backup keys stay as they are

**Decision**: no change. Each key is a Cloudflare account token with only "Workers R2 Storage
Bucket Item Write" on one bucket. Per the R2 docs this group "Can read, write, and list objects in
buckets"; changing lifecycle or lock rules needs the account-level "Workers R2 Storage Write". So
the keys cannot change their store's rules, make it public, or reach another bucket. The S3
credentials derive from the token (key id = token id, secret = SHA-256 of the value), as
`modules/cloudflare-token` already writes them into the vault.

Item Write includes delete. In prod the lock stops it (R2); in staging a leaked key can delete
staging backups, which the spec accepts.

## R4 — R2 usage alert: Cloudflare has none for this account, so the weekly drift run checks

**Decision**: no Cloudflare notification. The weekly drift workflow gains a step that reads the
account's total R2 storage with the read-only token and fails when it passes the threshold.

Cloudflare's only usage alert is "Usage Based Billing" (`billing_usage_alert`). It is "Included
with: Professional plans or higher". Its docs list products such as Argo and Load Balancing but do
not name R2 storage. Our zone is on the free plan, so the alert cannot be relied on.

The check:

- `scripts/r2-usage.sh` sums stored bytes over every bucket in the account. It uses the R2 metrics
  endpoint (`GET /accounts/{id}/r2/metrics`, payload plus metadata size, Standard class). **verify**
  the endpoint and its fields at the first run; fallback: the GraphQL `r2StorageAdaptiveGroups`
  dataset, which needs "Account Analytics Read" added to the read token in the same bootstrap PR.
- The threshold has one home: global's `r2_usage_alert_gb` variable (default 8, validated 1–10),
  exposed as the output `r2_usage_alert_bytes`. The drift job already has the state, so it reads the
  output. Nothing is duplicated in the workflow.
- Above the threshold, the step fails and opens or updates a GitHub issue titled
  `R2 storage above <n> GB (runbook r2-usage)`, as drift does for a non-empty plan. GitHub emails the
  owner about the failed run. Severity WARNING is in the issue title and the runbook.
- Weekly is enough: a nightly dump grows the store slowly, and 2 GB of headroom is weeks of growth.

**Spec impact**: FR-016's fallback branch applies. Constitution X asks for a storage alarm on every
new bucket; this check is it, recorded in Complexity Tracking because it is not a native alarm.

**Alternatives**: a Pro plan on the zone to get the billing alert (rejected: 25 USD a month); a
daily scheduled workflow (rejected: more noise for a slow quantity; drift already runs weekly and
holds the token); a Better Stack heartbeat fed by a script (rejected: the same script, plus another
moving part).

## R5 — The read-only token must read R2 and Pages

**Decision**: bootstrap PR adds `"Workers R2 Storage Read"` and `"Pages Read"` to
`global_plan_account_permissions`. Every global plan and drift run refreshes the new resources with
the read-only token (spec 002 R6), and the usage check uses it too. The everyday token already
holds "Workers R2 Storage Write" and "Pages Write" (spec 001), so applies need no change.

Without this, the first global plan after the PR fails with an authorization error, so the
bootstrap PR is applied first.

## R6 — Pages projects: Direct Upload, no source, explicit fields

**Decision**: per site, in a new `modules/pages`:

- `cloudflare_pages_project` with `name`, `production_branch = "main"` and **no `source` block**.
  That makes it a Direct Upload project: deploys come only from `wrangler pages deploy` in fabrica's
  CI. Cloudflare: "If you choose Direct Upload, you cannot switch to Git integration later", which
  is what FR-013 wants. A Git connection would need a `source` block and a GitHub app installed by
  hand.
- `cloudflare_pages_domain` with the project name and the custom domain.

Project names are `site`, `blog-1`, `blog-2` (spec). The `*.pages.dev` subdomain is unique across
Cloudflare, so a taken name gets a suffix. The module outputs the real `subdomain`, and the DNS
record uses that output, never the name.

**Drift**: the build guide warns of drift bugs. The provider fixed the known `deployment_configs`
PATCH bug in 5.28.1 (issue #7305); we pin `~> 5.30`. `build_config` and `deployment_configs` are
optional and computed, and we leave them unset because Direct Upload builds in fabrica's CI.
**verify**: the second plan after apply must be empty (SC-001). Fallback: `ignore_changes` on
`build_config` and `deployment_configs` only, recorded in Complexity Tracking. `source` stays watched
in every case, so a Git connection made by hand still shows as drift.

**Limits (free)**: 100 projects per account, 100 custom domains per project, 20,000 files of up to
25 MiB per site, 500 builds a month (Direct Upload uses none). Unlimited requests and bandwidth.

## R7 — Custom domains and their DNS records

**Decision**: global's `module.dns` creates a proxied CNAME for each site hostname with content
`<subdomain>` (for example `site-abc.pages.dev`). The records are merged into the zone's records
from `module.pages` outputs, so global's records-not-in-code guard sees them as ours. The adopted
`a-www` record (A to the unused 204.168.176.4) is replaced by `cname-www`.

Cloudflare: a CNAME made "without first associating the domain" with the project gives a 522. So
`module.dns` depends on `module.pages`, and the domain is attached before its record exists. In the
dashboard flow Cloudflare adds the CNAME itself "after you confirm your DNS record". The API flow may
or may not. **verify** at the first apply. Fallback: if a record already exists, the create fails
and the owner adopts it with an `import` block (constitution I). No hand change is left behind.

HTTPS and TLS 1.2 come from the zone's settings (spec 002), which cover proxied records. Pages
issues the certificate.

**Second blog**: its label is an owner value still to come (spec Clarifications). It must not be an
existing record, a `records_owned_elsewhere` name, `www` or `blog`. A validation in global refuses
those.

## R8 — The site-deploy token is unchanged

**Decision**: keep spec 001's token: "Pages Write" on the account, delivered by the owner copying
bootstrap's sensitive output `pages_deploy_token` into fabrica's CI secrets. Cloudflare's CI guide
asks for Account › Cloudflare Pages › Edit and offers no per-project scope. That is the accepted gap
(Q3).

The token can only act on Pages, which the proof shows by calling DNS, R2, tunnels and Access with
it and expecting 403. `README` "Rotating keys" and the runbook `pages-deploy-rotate` describe
rotation. The comment in `bootstrap/cloudflare.tf` that "brief 8 checks whether Pages' Git
integration removes this token" is closed: Git integration is ruled out (spec).

## R9 — Uptime monitors in global

**Decision**: global calls the existing `modules/uptime-monitor` with the three site hostnames
(`role = "site"`, `env = "prod"`, `stack = "global"`), `enabled = var.site_monitors_enabled`
(default false). Each monitor is created paused, as in spec 004, and turned on once the first deploy
of that site is proved.

Global gains the `BetterStackHQ/better-uptime` provider pin (same constraint as prod). The workflows
already pass `BETTERUPTIME_API_TOKEN` to every root. The lock file is regenerated for both platforms.
5 of the free 10 monitors are then in use.

One switch for all three is enough: the proof deploys a test page to every site. When fabrica's real
deploy replaces the test page, the monitors keep checking `https://<host>/`.

## R10 — Protecting the stores from deletion

**Decision**: extend the `allow-destroy` guard in `plan.yml` to global, matching only resources whose
address contains `cloudflare_r2_bucket` (the bucket, its lifecycle, its lock) or
`cloudflare_pages_project`. A global plan that destroys or replaces one of them fails unless the PR
carries the label. The rest of global (records, settings) keeps its current behaviour, so this PR's
own `a-www` replacement needs no label.

Tests also assert that both stores and the prod lock are present.

**Alternatives**: `prevent_destroy = true` in the module (rejected: a revert while the stores are
empty would need a code change first; the label keeps one mechanism for all data-bearing
deletions); guarding all of global (rejected: record edits are routine there).

## R11 — Proofs

**Decision**: two owner-run scripts, the same pattern as `scripts/media-proof.sh`, with results in
`docs/proofs/0008-r2-backups-pages.md`.

- `scripts/backup-proof.sh`: reads `pons-r2-backup-prod` and `pons-r2-backup-staging` from the prod
  vault with the pons profile into shell variables only (never echoed or written to disk). With the
  `aws` CLI against the R2 endpoint it checks:
  - own-store put, get, list: allowed;
  - each key on the other store (list, get, put, delete): refused;
  - prod delete and overwrite of a locked object: refused with 409;
  - staging delete: allowed;
  - bucket-config calls (put lifecycle, put CORS) with either key: refused;
  - anonymous `curl` of the stores: refused;
  - each token's policy, read back with the bootstrap-plan read token: only "Workers R2 Storage
    Bucket Item Write" on its own bucket. The S3 credentials cannot call other Cloudflare APIs at
    all, so this read-back is how "no other product" is proved.

  It leaves one marker object `proof/expiry-<date>` in each store for the expiry check.
- **Day-8 and day-31 follow-ups**: the marker is gone from staging by day 8 and from prod by day 31
  or 32 (R2).
- `scripts/pages-proof.sh`: the owner exports the deploy token from bootstrap's output into the
  environment (the delivery path the spec accepts). With `wrangler pages deploy` it uploads a
  one-file test page carrying a nonce to each project. It then checks:
  - `https://<host>/` serves the nonce over HTTPS within 5 minutes;
  - `http://` redirects to HTTPS;
  - `curl --tls-max 1.1` fails;
  - the token gets 403 on a DNS list, an R2 bucket list, a tunnel list, an Access app list and the
    account settings.

The rules are read back with the owner's credential (`terraform show` of the state, or the API) for
the "rules read back" row.

## R12 — PR order

1. **bootstrap**: read token gains R2 and Pages read (R5). Applied in `identity-apply`; then the owner
   checks the global plan still runs.
2. **global**: modules `r2` and `pages`, `stacks/global/backups.tf` and `sites.tf`, the `www`
   record change, monitors, the provider pin and lock file, outputs, the guard and usage check in
   the workflows, the scripts, runbook and guide. Needs the second blog's label before it can be
   planned.

One stack per PR (CLAUDE.md). No server-level change, so no uat run.

## R13 — Cost

0 USD. R2 free tier: 10 GB-month of Standard storage (average of daily peaks), 1 million Class A and
10 million Class B operations a month, free egress. Above it, Standard storage is 0.015 USD per
GB-month for subscriptions started before 2027-01-01, then 0.0185 from 2027-03-15 (Cloudflare's
announced change). Pages: free for this use. Better Stack: 5 of 10 free monitors. The OCI budget
does not see Cloudflare charges, so the 8 GB check is the only guard.
