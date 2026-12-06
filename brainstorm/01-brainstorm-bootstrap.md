# Brief 1: Bootstrap and the change pipeline

## Goal
Lay a safe foundation so that every later change to the cloud account, including changes to the
foundation itself, goes through a pull request, a reviewed plan and the owner's approval. A leaked
everyday key must never be able to take over the account.

## What
- Repository checks on every commit and pull request: formatting, validation, linting, security
  scanning, module docs, and an automated test framework that runs against plans and mocks only,
  never real resources.
- The parent `ai` compartment.
- Three private, versioned state stores: one for normal stacks, one for bootstrap only, and one for
  uat only. Each is readable only by the credential that needs it and by the owner.
- All identity (users, groups, permissions, keys) created only by bootstrap:
  - an everyday CI user with no identity rights, plus budget rights at tenancy level
  - a separate identity CI user, used only for bootstrap
  - a uat-only CI user limited to the uat compartment
  - a dev operator user that can only start and stop dev
  - `app-storage-prod` and `app-storage-staging`, each limited to its own media bucket
  - per-environment rules letting each environment's servers read only that environment's secret
    vault
  - pons's read access to the specific secrets it needs
- Cloudflare credentials:
  - a separate token-creating Cloudflare token, used only by bootstrap
  - per-bucket R2 keys and a Pages-only deploy token, created by bootstrap
- CI pipeline:
  - a plan posted on every pull request
  - applies only after the owner clicks Approve, in separate GitHub Environments for the everyday
    key, the identity key and the uat key
- The first bootstrap run from the owner's laptop. Its state then moves into the bootstrap state
  store, and every later bootstrap change goes through CI with approval.
- Proof that it works:
  - a second concurrent plan waits on the lock
  - the state stores are private and versioned
  - the everyday key cannot create users or read bootstrap or uat state
  - no key can act outside its scope

**In scope:** everything above; key rotation yearly and immediately on suspected exposure,
documented in the README.
**Out of scope:** creating the OCI tenancy and Cloudflare account, the Pay As You Go upgrade,
choosing the home region (a manual checklist); the global stack, budget and drift check (brief 2).
**Open questions:**
- Which home region to use. It must be chosen before the first run and cannot be changed.
- ~~Whether the secret vaults should also be created here~~ Resolved 2026-12-06: bootstrap creates
  the prod/uat/dev compartments and one vault per environment (spec 001).

## Why
State holds secrets, and identity rights amount to control of the whole account. Keeping identity
and state access split across narrowly scoped credentials means one leaked key opens very little.
Routing even foundation changes through CI with approval gives one reviewable, logged way of
working. Without this, every later brief would be built on a laptop-only, unreviewed base.

## Prompt for /specify
Set up the foundation of the terra infrastructure repository so that every change to our cloud
account goes through a pull request, a posted plan and the owner's explicit approval, and a leaked
everyday credential can never take over the account. The repository must check every commit for
formatting, validity, lint, security problems and up-to-date module docs. It must also run
automated tests that work only against plans and mocks, never real resources. Bootstrap creates the
parent compartment and three private, versioned state stores: one for normal stacks, one for
bootstrap itself, and one for the throwaway uat environment. Each can be read only by the
credential that needs it and by the owner. Bootstrap is the only place that creates users, groups,
permissions and keys. That covers:
- an everyday CI identity with no rights over identity
- a separate identity CI identity, used only for bootstrap
- a uat-only identity confined to the uat compartment
- a dev operator that can only start and stop the dev server
- separate prod and staging media-storage users
- per-environment rules letting servers read only their own environment's secrets
- the configuration tool's read access to the specific secrets it needs
- a separate token-creating Cloudflare credential, used only by bootstrap, that issues per-bucket
  backup keys and a site-deploy token

Applies run in CI only after the owner approves, with separate approval environments per
credential. The very first bootstrap run happens from the owner's laptop, and its state then moves
into its own store. Done means proving that a concurrent plan waits for the lock, that the stores
are private and versioned, and that no credential can act beyond its scope. Keys rotate yearly and
immediately on suspected exposure. The cost is zero.
