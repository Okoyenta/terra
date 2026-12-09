# Quickstart: validating spec 008

Each step names what it proves. Contracts:
[r2-and-pages-modules.md](./contracts/r2-and-pages-modules.md),
[global-and-bootstrap.md](./contracts/global-and-bootstrap.md). Record results in
`docs/proofs/0008-r2-backups-pages.md`.

## 0. Prerequisites

- The second blog's label is set in `stacks/global` (contract variable `blog_2_label`).
- R2 is enabled on the Cloudflare account (a payment method is on file; still free within limits).
- Owner laptop: OCI CLI with the owner and pons profiles, `aws` CLI v2, `wrangler`, `jq`, `curl`.

## 1. Locally, before each PR

```bash
pre-commit run --all-files        # fmt, validate, tflint, trivy, terraform-docs
scripts/run-tests.sh              # terraform test: modules/r2, modules/pages, global, bootstrap
```

Expected: all pass. On a scratch branch, each of these makes a test fail (SC-009):

- remove the expiry, or change 30 to 31;
- remove the prod lock, or set `lock_days > expire_days`;
- enable `r2.dev`;
- add a `source` block to a project;
- drop a site's monitor or record;
- change the 8 GB threshold outside 1–10.

## 2. PR 1 — bootstrap

The PR plan shows one change in place: the read token gains two permission groups. After
`identity-apply`, run a plan of global on any PR; it succeeds (R5).

## 3. PR 2 — global

The plan shows:

- 2 buckets, 2 lifecycles, 1 lock, 2 managed-domain settings;
- 3 projects, 3 domains;
- 3 CNAMEs, with `a-www` destroyed;
- 3 monitors (paused).

Nothing else. The guard passes without a label. After the apply:

```bash
terraform -chdir=stacks/global plan    # SC-001: No changes
```

If Pages shows a diff, apply research R6's fallback. If a CNAME create failed because one already
existed, adopt it with `import` (R7).

## 4. Proofs on the owner's laptop

```bash
PONS_PROFILE=<pons> scripts/backup-proof.sh     # US2, US3; FR-021
```

Expected: every row "yes":

- own-store put, get and list: allowed;
- each key on the other store: refused;
- prod delete and overwrite of a locked object: 409;
- staging delete: allowed;
- bucket-config calls: refused;
- anonymous reads: refused.

```bash
CLOUDFLARE_PAGES_TOKEN=<from bootstrap output> scripts/pages-proof.sh   # US5, US6; SC-006
```

Expected: each hostname serves the nonce over HTTPS within 5 minutes, `http://` redirects to HTTPS,
and the token gets 403 on DNS, R2, tunnels and Access. Then set `site_monitors_enabled = true` by PR
and confirm the three monitors are up (US7).

Read the rules back with the owner's credential: prod expire 30 days with lock 30 days; staging
expire 7 days with no lock; both abort uploads at 7 days; `r2.dev` disabled.

## 5. Expiry follow-ups

- Day 8: `proof/expiry-<date>` is gone from `ai-backups-staging`.
- Day 31 (at the latest day 32): it is gone from `ai-backups-prod`. If not, apply R2's fallback.

## 6. Usage check

Run `drift.yml` by hand (workflow_dispatch). The usage step prints the total and passes. To prove
the failure path without storing 8 GB, run `scripts/r2-usage.sh` locally with a threshold of 1 byte
(the threshold is an argument) and confirm it exits 1 with the runbook name in the message.
