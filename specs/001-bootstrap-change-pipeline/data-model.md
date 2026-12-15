# Data Model: Bootstrap and the Change Pipeline

**Feature**: [spec.md](./spec.md) | **Decisions**: [research.md](./research.md)

All OCI resources carry freeform tags `env = "shared"` (or the environment for env-scoped
resources), `stack = "bootstrap"`, `managed_by = "terra"`. Names below are display names and are
validated in variables (lowercase, `[a-z0-9-]`).

## Compartment

| Field | Rule |
|---|---|
| name | `ai`, `prod`, `uat`, `dev` (children of `ai`), `terraform` (child of tenancy root) |
| parent | tenancy root for `ai` and `terraform`; `ai` for environments |
| enable_delete | `false` (deleting needs a reviewed code change first) |

Relationships: each environment compartment holds exactly one Vault; `terraform` holds the three
State stores and the alert topic.

## State store

| Field | Rule |
|---|---|
| name | `terraform-state` \| `terraform-state-bootstrap` \| `terraform-state-uat` |
| compartment | `terraform` |
| access_type | `NoPublicAccess` (test-asserted) |
| versioning | `Enabled` (test-asserted) |
| writers/readers | owner (Administrators) + the identities in the table below, by bucket-name condition |
| alarm | `StoredBytes > 1 GB`, severity `WARNING`, runbook `#state-store-growth` |

| Store | State keys | Reachable by |
|---|---|---|
| `terraform-state` | `stacks/global/…`, `stacks/prod/…`, `stacks/dev/…` | `terraform-ci`, `terraform-ci-plan` |
| `terraform-state-bootstrap` | `bootstrap/terraform.tfstate` | `terraform-identity`, `terraform-identity-plan` |
| `terraform-state-uat` | `stacks/uat/terraform.tfstate` | `terraform-uat` |

## Vault

| Field | Rule |
|---|---|
| name | `<env>-vault`, env ∈ {prod, uat, dev} |
| type | `DEFAULT` (virtual) |
| master key | `<env>-secrets-key`, protection `SOFTWARE`, AES-256 |
| deletion | scheduled, ≥ 7 days, cancellable (runbook `#vault-deletion`) |

Secret naming (see [contracts/vault-secrets.md](./contracts/vault-secrets.md)): `server-*` are
readable by that environment's servers; `pons-*` by pons when listed in `pons_secret_names`.

## Identity (user + group)

| Field | Rule |
|---|---|
| name | user and group share the name |
| capabilities | only the one credential type used; console password, auth tokens, SMTP, DB credentials off. Amended by spec 012: SMTP is the one type of `alert-mail`, and stays off for every other identity. Amended by spec 015: auth tokens are the one type of `registry-publish` and `registry-fetch`, and stay off for every other identity. Found 2026-12-14: DB credentials and OAuth2 client credentials are on for every user, because the OCI provider cannot set them; no identity holds one |
| api_public_keys | list of committed `bootstrap/keys/<name>-<yyyymm>.pub.pem` (max 3) |
| customer_secret_key | media-storage identities only (max 2) |
| holder | the GitHub Environment or consumer holding the private half / secret |

| Identity | Credential | Holder |
|---|---|---|
| `terraform-ci` | API key | GitHub env `everyday-apply` |
| `terraform-ci-plan` | API key | GitHub env `everyday-plan` |
| `terraform-identity` | API key | GitHub env `identity-apply` |
| `terraform-identity-plan` | API key | GitHub env `identity-plan` |
| `terraform-uat` | API key | GitHub env `uat` |
| `dev-operator` | API key | GitHub env `dev-operator` |
| `pons` | API key | pons GitHub envs `staging`, `prod`, `shared` (amended by spec 011) |
| `pons-uat-dev` | API key | pons GitHub envs `uat`, `dev` (spec 011) |
| `app-storage-prod` | customer secret key | prod vault secret `pons-media-prod-s3` |
| `app-storage-staging` | customer secret key | prod vault secret `pons-media-staging-s3` |
| `alert-mail` (spec 012) | SMTP credential | prod vault secret `pons-alert-mail-smtp` |
| `registry-publish` (spec 015) | auth token | prod vault secret `registry-publish`, copied by the owner into fabrica |
| `registry-fetch` (spec 015) | auth token | prod vault secret `pons-registry-fetch` |
| `registry-cleanup` (spec 015) | API key | GitHub env `registry-cleanup` |

## Dynamic group (server identity)

| Field | Rule |
|---|---|
| name | `<env>-servers` |
| matching rule | `ALL {instance.compartment.id = '<env compartment id>'}` (id from the compartment module output, never hard-coded) |
| grant | `read secret-bundles in compartment ai:<env>` (own vault only; research.md V3 fallback) |

## Permission rule (policy)

One policy per identity, in the compartment where its widest statement applies (tenancy for
tenancy-level statements). Statement content is fixed in [research.md R5](./research.md) and
asserted by `bootstrap/tests/invariants.tftest.hcl`:

- no statement grants `all-resources` in `tenancy` or in `ai`;
- `terraform-ci*` statements never `manage`, `use` or `read` `users`, `groups`,
  `dynamic-groups`, `policies`, `compartments`, `tag-namespaces` or `api-keys` (only `inspect
  compartments`), never name `ai:uat`, and never a state bucket other than `terraform-state`;
- `*-plan` statements only `read`/`inspect`, except the lock rule limited to `*.lock` objects;
- `terraform-uat` statements name no compartment other than `ai:uat` (except `inspect
  compartments` and `read objectstorage-namespaces`) and no bucket other than
  `terraform-state-uat`;
- every object statement on a `terraform` compartment bucket carries a `target.bucket.name`
  condition.

## Cloudflare token

| Field | Rule |
|---|---|
| name | `everyday`, `bootstrap-plan`, `r2-backup-prod`, `r2-backup-staging`, `pages-deploy` |
| owner | account (not a person) |
| issuer | token-creator, held only in `identity-apply` |
| policies | per [research.md R9](./research.md); R2 tokens limited to one bucket resource each |
| rotation | `time_rotating` 365 days in `replace_triggered_by`; immediate via `-replace` input |
| delivery | `everyday` → GitHub env `everyday-apply`, `bootstrap-plan` → `identity-plan` (owner copies from sensitive outputs); R2 → prod vault `pons-r2-backup-<env>`; `pages-deploy` → sensitive output → fabrica CI secret |

## Key lifecycle (state transitions)

```text
generated (laptop, private half never committed)
  → registered (PR adds .pub.pem; apply after approval)
  → in use (private half stored with the holder; local copy deleted)
  → superseded (new key registered; holder switched)
  → revoked (PR removes old .pub.pem; apply)            ── yearly, or immediately on suspicion
```

Issued keys (customer secret keys, Cloudflare tokens) skip "generated": `issued → in use →
replaced (apply with replace) → old value revoked by the replace`.

## Approval environment (GitHub Environment)

| Field | Rule |
|---|---|
| name | `everyday-plan`, `everyday-apply`, `identity-plan`, `identity-apply`, `uat`, `dev-operator` |
| secrets | exactly one OCI credential (+ one Cloudflare token for the `*-apply` pair) |
| reviewers / branches | per [research.md R7](./research.md) |
