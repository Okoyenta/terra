# Data Model: App Image Registry

**Feature**: [spec.md](./spec.md) | **Research**: [research.md](./research.md)

## App list (`stacks/prod/registry.tf`)

| Field | Type | Rule |
|---|---|---|
| key | string | the app name; `^[a-z][a-z0-9-]{1,38}[a-z0-9]$`; validated in `modules/registry` |
| value | object `{ description = string }` | one line saying what the app is; not empty |

First and only entry: `pons-test` (pons's test image). Adding an app = one entry (SC-007).

## Repository (`modules/registry`, one per app)

| Attribute | Value |
|---|---|
| `display_name` | `fabrica/<app>` (forces replacement if changed: guarded by `allow-destroy`) |
| `compartment_id` | `ai/prod` |
| `is_public` | `false`, fixed in the module; a test fails otherwise |
| `is_immutable` | `false` (Oracle: not supported yet; research R9) |
| `readme` | text: app description, "published by fabrica, fetched by pons by fingerprint" |
| `freeform_tags` | `env = prod`, `stack = prod`, `role = registry`, `app = <app>`, `managed_by = terra` |

Module outputs: `host` (`ocir.<region>.oci.oraclecloud.com`), `namespace`, `repositories`
(app → `<namespace>/fabrica/<app>`).

## Identities (`bootstrap/identities.tf`)

| Identity | Credential | Rights (summary; exact statements in research R4, R5, R8) | Secret |
|---|---|---|---|
| `registry-publish` | auth tokens, labels from `REGISTRY_PUBLISH_TOKENS` | inspect, read, update in `fabrica/*` in `ai:prod`, except delete / remove version / restore | `registry-publish` (prod vault) |
| `registry-fetch` | auth tokens, labels from `REGISTRY_FETCH_TOKENS` | read in `fabrica/*` in `ai:prod` | `pons-registry-fetch` (prod vault) |
| `registry-cleanup` | API key `keys/registry-cleanup-<yyyymm>.pub.pem` | inspect, read in `fabrica/*`; update only as `DeleteContainerImage`; read the two media buckets; publish to `ai/prod` topics | none (GitHub environment `registry-cleanup`) |

Every other identity: `can_use_auth_tokens = false` (FR-010; asserted in `bootstrap/tests`).

Everyday credentials gain: `terraform-ci` `manage repos in compartment ai:prod`; `terraform-ci-plan`
`read repos in compartment ai:prod`.

### Token labels (per identity)

| Field | Rule |
|---|---|
| list | 1–2 labels, distinct, `^[a-z0-9-]+$` (Oracle allows 2 tokens per user) |
| delivered | the last label; its token is written to the secret |
| state | `["1"]` normal → `["1","2"]` rotating → `["2"]` done; never reuse a label |

## Secrets (prod vault, JSON)

`pons-registry-fetch` and `registry-publish` share one shape:

```json
{ "registry": "ocir.eu-frankfurt-1.oci.oraclecloud.com", "username": "<namespace>/registry-fetch",
  "token": "<auth token>", "repository_prefix": "<namespace>/fabrica/" }
```

`username` form settled by V2. Name and id never change on rotation.

## Version (in the registry, not in Terraform)

| Field | Meaning |
|---|---|
| fingerprint | manifest digest `sha256:…`; what pons runs |
| release label | set once by fabrica (for example `2026.12.15-1` or a commit id); never reused |
| deploy labels | any of `prod`, `prod-previous`, `staging`, `staging-previous`; moved by fabrica at deploy and rollback |
| created | time the image was first pushed |
| media type | single manifest (expected) or image index (research R9) |

### Deploy label moves (fabrica, at each deploy)

| Event | Moves |
|---|---|
| deploy X to staging | `staging-previous` → current `staging` image; `staging` → X |
| promote X to prod | `prod-previous` → current `prod` image; `prod` → X |
| roll prod back | `prod` → `prod-previous` image (`prod-previous` stays) |

## Clean-up rule (`scripts/registry-cleanup.sh`, per repository)

An image is **kept** if any of:

0. its digest is named, for that repository, by pons's version files: now, or before the entry's last change
   (`scripts/pons-protected.py`; pons's `contracts/registry-cleanup.md`, owner's decision of 2026-12-24);
1. it carries a deploy label;
2. it is among the 5 newest **labelled** images by created time;
3. it is labelled and younger than 30 days;
4. it is unlabelled and younger than 7 days, or the repository holds an image index, or the media type
   is unknown (V7).

Everything else is deleted. Repositories not under `fabrica/` are never touched. If pons's version files
cannot be read, the run is a dry run and warns. A run that would
delete more than 20 images, or every labelled image of a repository, stops without deleting and fails
(guard against a bad listing). Dry run prints the same decisions and deletes nothing.

Constants in the workflow file: `KEEP_NEWEST=5`, `MIN_AGE_DAYS=30`, `UNLABELLED_DAYS=7`,
`MAX_DELETIONS=20`, `WARN_GIB=16`. `scripts/tests/registry-cleanup.test.sh` fails if `KEEP_NEWEST < 5`,
a deploy label is dropped from the kept set, or the schedule is removed (FR-014).

## Storage check

| Field | Value |
|---|---|
| sum | registry `billable_size_in_gbs` over `fabrica/*` + `approximateSize` of `ai-media-prod` and `ai-media-staging` |
| threshold | 16 GiB (of 20 GiB free) |
| route | message to `prod-alerts`, severity WARNING, runbook `registry-storage`; the run fails |
| clears | the next run under the threshold publishes nothing |

## Runbook entries (`docs/runbook.md`)

`registry-storage`, `registry-cleanup-failed`, `registry-token-rotate` (publish and fetch, routine and
leak), `registry-image-restore` (48-hour undelete, rebuild from fabrica, roll forward),
`registry-unreachable`, `registry-app-add` (add and remove an app).
