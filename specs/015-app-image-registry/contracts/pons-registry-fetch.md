# Contract: `pons-registry-fetch` (terra → pons)

Becomes `docs/pons/image-registry.md` in PR 2.

## What pons gets

- **Secret**: `pons-registry-fetch` in the prod vault (`ai/prod`). Its id is the prod output
  `registry_fetch_secret_id`. Read with the production `pons` identity only; `pons-uat-dev` and every
  server identity are refused.
- **Content** (JSON): `registry`, `username`, `token`, `repository_prefix` (data-model.md *Secrets*).
- **Outputs** (prod): `registry_host`, `registry_repositories` (app → full path).

## What the credential can do

List and fetch versions in `fabrica/*`. It cannot publish, move a label, delete, or reach anything else.

## What pons must do

1. Log production servers in with the secret's `username` and `token`, reading the token on standard input,
   never as an argument and never into a file other than the container runtime's credential store.
2. Run every app by **fingerprint** (`<repository>@sha256:…`), never by a label alone (FR-009). Labels are
   for people; fingerprints are what runs.
3. Staging and prod use the same secret; uat and dev have none (spec FR-018). A uat run stops at login.
4. After a rotation (`registry-token-rotate`): re-read the secret and log in again on every production
   server before the owner removes the old label. Running containers are unaffected; only new fetches need
   the new token.
5. Third-party images come from their own publishers, not from this registry.

## Relies on

- fabrica moving the deploy labels with every deploy and rollback (contracts/fabrica-publishing.md), so
  the version pons runs and its rollback target are never cleaned up.
