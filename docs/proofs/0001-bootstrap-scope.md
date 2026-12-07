# Proof 0001: bootstrap first run and scope

Spec 001 (FR-028, SC-001 to SC-008). Sections are filled in as each owner step is done.

## First run (T046)

- **Date:** 2026-12-06 to 2026-12-07
- **Where:** owner's laptop, owner's `DEFAULT` OCI profile, local state; Terraform 1.15.5,
  oracle/oci 9.15.0, cloudflare 5.30.0, time 0.14.2
- **Tenancy:** home region `eu-frankfurt-1`; upgraded from Free Tier to Pay As You Go on
  2026-12-07 (see "Limits" below)
- **Result:** 95 resources under management; a fresh plan then showed `No changes.`

| Resource type | Count |
|---|---|
| `oci_identity_compartment` (`ai`, `ai/prod`, `ai/uat`, `ai/dev`, `terraform`) | 5 |
| `oci_objectstorage_bucket` (state stores; `NoPublicAccess`, versioning `Enabled`) | 3 |
| `oci_monitoring_alarm` (state-store growth, WARNING) | 3 |
| `oci_ons_notification_topic` / `oci_ons_subscription` (email confirmed by the owner) | 1 / 1 |
| `oci_kms_vault` (`DEFAULT`) / `oci_kms_key` (`SOFTWARE`) | 3 / 3 |
| `oci_identity_user` / `oci_identity_group` / `oci_identity_user_group_membership` | 9 / 9 / 9 |
| `oci_identity_user_capabilities_management` | 9 |
| `oci_identity_api_key` (public halves from `bootstrap/keys/`) | 7 |
| `oci_identity_customer_secret_key` (media storage) | 2 |
| `oci_identity_policy` (9 identities + 3 server rules; no `manage all-resources in tenancy`) | 12 |
| `oci_identity_dynamic_group` (`prod-servers`, `uat-servers`, `dev-servers`) | 3 |
| `oci_vault_secret` (media and R2 backup keys, prod vault) | 4 |
| `cloudflare_account_token` (everyday, bootstrap-plan, pages-deploy, r2-backup-prod, r2-backup-staging) | 5 |
| `time_rotating` | 7 |
| **Total** | **95** |

### What the first real run uncovered (all fixed in code)

| Problem | Cause | Fix |
|---|---|---|
| Plan: "Duplicate object key" on Cloudflare permission groups | Seven group names exist at both account and zone level | `cloudflare-token` picks the group whose scope matches each policy's resources (`b17fa59`) |
| 9 users: "The primary email must be specified" | The tenancy uses Identity Domains, which require an email on every user | Each user gets a `+<name>` tag of the alert address (`afcb1b7`) |
| 3 server policies: "Compartment ai:prod does not exist" | Policies name compartments by path, so Terraform created them before the compartments were visible | `server_identity` depends on the compartments (`afcb1b7`) |
| uat and dev vaults: `LimitExceeded` | Free Tier allows 1 virtual vault per region | Owner upgraded to Pay As You Go (limit 10); design unchanged |
| `dev-operator` membership: 409 duplicate member | OCI's create call timed out, the provider's retry found it already done | Adopted with a one-off `import` block (owner-approved), then the block was removed |

### Limits (Pay As You Go, read 2026-12-07)

Relevant to later briefs: A1 250 OCPU / 1,666 GB per AD; block storage 61,440 GB per AD;
VCNs 50; **NAT gateways 1 per region** (owner chose to design around it rather than request more);
internet gateways 1 (unused); MySQL HeatWave free 1 (AD-1 only); virtual vaults 10; alarms 500.
Always Free still caps A1 at 4 OCPU / 24 GB and volumes at 200 GB in total; usage beyond is billed.

## State moved to its store (T047)

- **Date:** 2026-12-07. `bootstrap/backend.tf` added (bucket `terraform-state-bootstrap`, key
  `bootstrap/terraform.tfstate`; namespace, region and profile as partial config at init).
- Owner ran `terraform -chdir=bootstrap init -migrate-state -force-copy` with the owner profile.
- The bucket then held `bootstrap/terraform.tfstate` (960,528 bytes); a plan against it showed
  `No changes.` (exit 0 with `-detailed-exitcode`).
- That plan created and then removed `bootstrap/terraform.tfstate.lock`; versioning keeps both lock
  versions as a record, and no current lock object remains.
- The local `bootstrap/terraform.tfstate` is kept as a backup until CI's plan shows `No changes.`
  (T054), then deleted.

## CI takes over (T054)

- **Date:** 2026-12-07. Six environments created (`gh api`); no required reviewers (constitution VI,
  Active Exception: GitHub free plan, private repository); `everyday-apply`, `identity-apply` and
  `dev-operator` accept `main` only.
- Secrets loaded by a one-off script straight from their sources (nothing printed); every
  environment holds exactly its own credential set (`gh secret list`, names only).
- Draft PR #1: `checks` passed; `plan (bootstrap)` with the `identity-plan` credentials read the
  remote state and posted `0 to add, 0 to change, 0 to destroy` (run 47729964566).
- Then deleted: local `bootstrap/terraform.tfstate` and `.backup`, and the laptop copies of the six
  CI private keys. pons's key is kept until it is placed in the pons repository.

## Pipeline (T055)

Date 2026-12-07 (SC-001 to SC-003, FR-023, FR-024).

| Step | Evidence | Result |
|---|---|---|
| PR #2 rewords `dev-operator`'s description | `plan (bootstrap)` comment: `0 to add, 2 to change, 0 to destroy` | as expected |
| Merge #2 | only `checks` ran on `main`; a laptop plan still showed `2 to change` | nothing applied on merge |
| `apply` started with wrong counts (`0 to add, 1 to change, 0 to destroy`) | run 47732462005: "Plan differs from the one you reviewed ... Nothing applied." | refused |
| PR #4 fixes `terraform-identity-plan`'s description | plan comment `0 to add, 2 to change, 0 to destroy`; merge applied nothing (laptop plan `2 to change`) | as expected |
| `apply` started with `0 to add, 2 to change, 0 to destroy` | run 47733871082: `Apply complete! Resources: 0 added, 2 changed, 0 destroyed.` | applied |
| Afterwards | laptop plan: `No changes.` | in sync |

### Finding and break-glass apply

The refused run showed CI's `terraform-identity` planning `9 to add`: it refreshed all nine group
memberships as deleted. Its `manage groups ... where target.group.name != 'Administrators'` rule
never matches membership reads (they carry no `target.group.name`), so OCI answered 404. PR #3
added `read groups in tenancy` (read-only; the Administrators protection on writes is unchanged) and
a test that guards it.

CI could not apply that fix itself (its plan still saw the memberships as missing), so the owner
approved a **break-glass apply from the laptop** with the owner profile: a saved plan from `main`
at `01da9bc` with exactly the PR's counts (`0 to add, 3 to change, 0 to destroy`), applied as
saved. A no-change `apply` run as `terraform-identity` then reported `No changes.`
(run 47733116925).

## Stores private and versioned (T048)

Date 2026-12-07, read-only checks (FR-006, FR-028b).

| Store | Anonymous list (`GET /n/<ns>/b/<bucket>/o/`) | Anonymous read of a state key | `public-access-type` | `versioning` |
|---|---|---|---|---|
| `terraform-state` | 404 | 404 | `NoPublicAccess` | `Enabled` |
| `terraform-state-bootstrap` | 404 | 404 | `NoPublicAccess` | `Enabled` |
| `terraform-state-uat` | 404 | 404 | `NoPublicAccess` | `Enabled` |

OCI answers unauthenticated requests to private buckets with 404, so it does not even confirm the
bucket exists.

**Previous versions are kept:** in `terraform-state-bootstrap`, the lock object
`bootstrap/terraform.tfstate.lock` has two put versions (216 and 225 bytes) and two delete markers
from the two plans of T047. The 216-byte version was read back after its deletion and holds the
lock record (`ID`, `Operation = OperationTypePlan`, `Who`, `Created`, ...). The state object
itself has one version so far, because no-change plans do not rewrite it; restoring a state version
follows `docs/runbook.md#state-restore`.

## Lock (T056)

Date 2026-12-07, owner's laptop and profile, against `terraform-state-bootstrap` (FR-028a, SC-005).
Plan A was started first; plan B started only once A's lock object existed in the bucket, so the
two always overlapped.

| Round | Plan A | Plan B |
|---|---|---|
| both `-lock-timeout=0s` | `No changes.` | refused after 5 s: `Error acquiring the state lock`, naming the holder (below) |
| B with `-lock-timeout=2m` | `No changes.` | waited 29 s for A to release the lock, then `No changes.` |

Lock holder shown to plan B in round 1:

```
ID:        4d8c2c00-48cb-1315-27b5-37d5a926c221
Path:      bootstrap/terraform.tfstate
Operation: OperationTypePlan
Who:       <owner>@<laptop>
Version:   1.15.5
Created:   2026-12-07 01:50:14 UTC
```

After both rounds no lock object was left in the bucket.

## Scope proof (T059)

Date 2026-12-07 (FR-028c, SC-004). The six CI credentials were proved in `scope-proof.yml` on `main`
(run 47734287716, all jobs passed); pons was proved from the owner's laptop with pons's key and a
temporary config. Denied writes that had succeeded would have been deleted at once and failed the
case; none succeeded.

| Identity | Denied (just outside its scope) | Allowed (inside) | Result |
|---|---|---|---|
| `terraform-ci` (everyday) | create a user; read `terraform-state-bootstrap`; read `terraform-state-uat`; list instances in `ai:uat`; list policies | read `terraform-state`; list instances in `ai:prod` | 7/7 |
| `terraform-ci-plan` | the same five, plus write an object to `terraform-state` | read `terraform-state`; list instances in `ai:prod` | 8/8 |
| `terraform-identity` | read `terraform-state`; read `terraform-state-uat` | read `terraform-state-bootstrap`; list users | 4/4 |
| `terraform-identity-plan` | create a user; write an object to `terraform-state-bootstrap`; read `terraform-state` | list users; read `terraform-state-bootstrap` | 5/5 |
| `terraform-uat` | create a user; read `terraform-state`; read `terraform-state-bootstrap`; list instances in `ai:prod` | read `terraform-state-uat`; list instances in `ai:uat` | 6/6 |
| `dev-operator` | list instances in `ai:prod`; read `terraform-state`; list vaults in `ai:dev` | list instances in `ai:dev` | 4/4 |
| `pons` | read a secret not granted (`server-*`); read `terraform-state` | read `pons-media-prod-s3` (value discarded); list instances in `ai:prod` | 4/4 |
| anonymous | list each of the three state stores | none | 3/3 |

**41 of 41 cases as expected.** The media-storage and R2 keys' bucket-to-bucket denial is proven in
briefs 7 and 8 (spec delta D3), when those buckets exist.

## Rotation (T065)

Date 2026-12-07 (US5, SC-007; README "Rotating keys"). Target: under 30 minutes each.

### A. `terraform-ci-plan` API key: 18 min 37 s (02:19:48 to 02:38:25 UTC)

| Step | Evidence |
|---|---|
| New pair generated on the laptop; PR #5 adds `terraform-ci-plan-202612-2.pub.pem` (and allows a `-<n>` suffix for a second key in a month) | plan `1 to add, 0 to change, 0 to destroy` |
| Merge; `apply` with those counts | run 47735306823: `1 added`; the user held both keys (`7a:7d:…`, `11:08:…`) |
| `OCI_PRIVATE_KEY` / `OCI_FINGERPRINT` swapped in `everyday-plan`; laptop copy deleted | `gh secret list` update times |
| Consumer keeps working | `scope-proof.yml` run 47735521569: `everyday-plan` job passed with the new key |
| PR #6 removes the old `.pub.pem`; merge; `apply` with `0 to add, 0 to change, 1 to destroy` | run 47736845287: `1 destroyed` |
| Old key rejected | OCI lists only `11:08:3b:68:…` for the user; the old key is no longer registered |

### B. `r2-backup-staging` token: 6 min 34 s (02:38:35 to 02:45:09 UTC), including a fix

| Step | Evidence |
|---|---|
| First `replace` run refused the address | run 47736982270: `xargs` in `apply.yml` had stripped the quotes from `module.cloudflare_token["r2-backup-staging"]…`; nothing applied |
| Fix: trim in bash (PR #7, workflow only) | tested locally with both README addresses and a malicious input (still refused) |
| Preview with `0 to add, 0 to change, 0 to destroy` | run 47737469654 refused and showed `1 to add, 1 to change, 1 to destroy` |
| `apply` with those counts | run 47737583858: `1 added, 1 changed, 1 destroyed` |
| Old token rejected | Cloudflare no longer lists `75398498…`; `terra-r2-backup-staging` is now `ba6f2c90…`, issued 02:44:47 UTC |
| Consumer keeps working | vault secret `pons-r2-backup-staging` version 2 is `CURRENT`, version 1 `PREVIOUS`; pons reads `CURRENT` |

## Success criteria walkthrough (T070)

Date 2026-12-07. Each criterion against the evidence above.

| Criterion | Verdict | Evidence |
|---|---|---|
| SC-001: every change after the first run arrives by PR with a posted plan and an owner approval; none from a laptop or console | **Met, with two recorded exceptions** | PRs #2–#7 each posted a plan and were applied only by owner dispatch with matching counts. Exceptions: (1) the owner-approved **break-glass** laptop apply of PR #3, which CI could not apply itself (see "Pipeline"); (2) **rotation `replace` runs** have no PR by design: they are approved by owner dispatch after a refused preview showed the plan (README "Rotating keys"). Approval is by dispatch, not a reviewer click (constitution VI, Active Exception). Account-level setup outside terra (Pay As You Go upgrade, token-creator, laptop API key) was done in the consoles, as the spec's prerequisites. |
| SC-002: each of six check kinds catches its planted defect, locally and on the PR | Met | `docs/proofs/0000-checks.md` |
| SC-003: tests run with no credentials and no cloud calls | Met | `checks.yml` has no credentials; `scripts/run-tests.sh` refuses cloud variables and runs behind an unroutable proxy; 8 suites pass in CI |
| SC-004: 100% of out-of-scope attempts denied, 100% in-scope allowed | Met (bucket-to-bucket for media/R2 keys deferred to briefs 7 and 8, delta D3) | "Scope proof": 41 of 41 |
| SC-005: a second concurrent plan never runs alongside the first | Met | "Lock": refused at `0s`, waited 29 s at `2m` |
| SC-006: stores deny anonymous access and keep previous versions | Met | "Stores private and versioned"; on 2026-12-07 `terraform-state-bootstrap` held 7 versions of `bootstrap/terraform.tfstate` |
| SC-007: a key rotated by the README in under 30 minutes, no consumer outage | Met | "Rotation": API key 18 min 37 s, token 6 min 34 s |
| SC-008: 0 USD a month | Met so far | OCI usage API for 2026-12-01 to 2026-12-08 returned no cost rows (computed cost 0; usage data can lag up to a day); Cloudflare tokens and R2 tokens are free. Recheck on the first invoice after the Pay As You Go upgrade. |

### Defects the real runs found (all fixed, each with a test or proof)

1. Cloudflare permission names repeat across account and zone scopes (`b17fa59`).
2. Identity Domains require an email on every user; policies raced their compartments (`afcb1b7`).
3. Free Tier allowed one vault; resolved by the owner's Pay As You Go upgrade.
4. `terraform-identity` could not read memberships under its conditional rule (PR #3, test added).
5. `apply.yml` stripped quotes from `replace` addresses (PR #7).
6. GitHub's free plan has no reviewers or branch protection on private repositories (approval by dispatch, constitution 1.1.1).

