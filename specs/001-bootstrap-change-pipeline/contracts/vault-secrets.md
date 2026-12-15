# Contract: vault secrets written by bootstrap

Naming rule: every secret in an environment's vault is readable by that environment's servers
(research.md V3); `pons-*` secrets are readable by pons when listed in `pons_secret_names`.
`server-*` remains the naming convention for secrets meant for servers. Nothing else may read a vault except the owner, the
identity credential (writer) and, for prod and dev, the everyday credential (which manages those
stacks). In `uat-vault` the everyday credential writes the two secrets global owns and its plan
credential reads their metadata only; the uat credential reads metadata only (spec 005 R2, R3).

| Secret | Vault | Content (JSON) | Writer | Readers |
|---|---|---|---|---|
| `pons-media-prod-s3` | `prod-vault` | `{"access_key_id","secret_access_key","endpoint","bucket":"ai-media-prod"}` | bootstrap | pons |
| `pons-media-staging-s3` | `prod-vault` | same, `"bucket":"ai-media-staging"` | bootstrap | pons |
| `pons-r2-backup-prod` | `prod-vault` | `{"access_key_id","secret_access_key","endpoint","bucket":"ai-backups-prod"}` | bootstrap | pons |
| `pons-r2-backup-staging` | `prod-vault` | same, `"bucket":"ai-backups-staging"` | bootstrap | pons |
| `server-app-tunnel-token` | `prod-vault` | Cloudflare tunnel run token (base64) | prod stack (spec 004) | prod servers (first boot) |
| `server-workers-tunnel-token` | `prod-vault` | Cloudflare tunnel run token (base64) | prod stack (spec 004) | prod servers (first boot) |
| `pons-access-ci` | `prod-vault` | `{"client_id","client_secret"}` of Access service token `prod-ci` | prod stack (spec 004) | pons, CI deploys |
| `pons-betterstack-heartbeat` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for Alertmanager | prod stack (spec 009) | pons |
| `pons-betterstack-backup-mysql-prod` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the production main database (MySQL) nightly backup | prod stack (spec 013) | pons |
| `pons-betterstack-backup-mysql-staging` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the staging main database (MySQL) nightly backup | prod stack (spec 013) | pons |
| `pons-betterstack-backup-postgres-prod` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the production AI database (PostgreSQL) nightly backup | prod stack (spec 013) | pons |
| `pons-betterstack-backup-postgres-staging` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the staging AI database (PostgreSQL) nightly backup | prod stack (spec 013) | pons |
| `pons-betterstack-settings-export` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the weekly settings export | prod stack (spec 013) | pons |
| `pons-betterstack-restore-drill` | `prod-vault` | `{"url"}` of the Better Stack heartbeat for the monthly restore drill | prod stack (spec 013) | pons |
| `pons-alert-mail-smtp` | `prod-vault` | `{"host","port","username","password","from"}` for production alert mail | bootstrap (spec 012) | pons |
| `pons-registry-fetch` | `prod-vault` | `{"registry","username","token","repository_prefix"}`: registry login that may only fetch fabrica's images | bootstrap (spec 015) | pons |
| `registry-publish` | `prod-vault` | same shape: registry login that may publish fabrica's images; not `pons-*`, so neither pons nor a server can read it | bootstrap (spec 015) | the owner, who copies it into fabrica's release environment |
| `server-uat-tunnel-token` | `uat-vault` | Cloudflare tunnel run token (base64) of the permanent uat tunnel | global stack (spec 005) | the uat server (first boot) |
| `pons-access-ci` | `uat-vault` | `{"client_id","client_secret"}` of Access service token `uat-ci` (opens `ssh-uat` only) | global stack (spec 005) | `pons-uat-dev` (spec 011), the uat server |

Later briefs add `server-<role>-tunnel-token` (brief 4, uat 5, dev 10), `pons-mysql-admin`
(brief 6) and `pons-betterstack-heartbeat` (brief 9, done by spec 009); each `pons-*` addition also extends
`pons_secret_names` in bootstrap in the same PR.

On rotation the secret gets a new version with the new value; the old version is retired.
Readers always read the current version.
