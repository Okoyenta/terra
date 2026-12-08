# Contract: vault secrets written by bootstrap

Naming rule: every secret in an environment's vault is readable by that environment's servers
(research.md V3); `pons-*` secrets are readable by pons when listed in `pons_secret_names`.
`server-*` remains the naming convention for secrets meant for servers. Nothing else may read a vault except the owner, the
identity credential (writer) and, for prod and dev, the everyday credential (which manages those
stacks).

| Secret | Vault | Content (JSON) | Writer | Readers |
|---|---|---|---|---|
| `pons-media-prod-s3` | `prod-vault` | `{"access_key_id","secret_access_key","endpoint","bucket":"ai-media-prod"}` | bootstrap | pons |
| `pons-media-staging-s3` | `prod-vault` | same, `"bucket":"ai-media-staging"` | bootstrap | pons |
| `pons-r2-backup-prod` | `prod-vault` | `{"access_key_id","secret_access_key","endpoint","bucket":"ai-backups-prod"}` | bootstrap | pons |
| `pons-r2-backup-staging` | `prod-vault` | same, `"bucket":"ai-backups-staging"` | bootstrap | pons |
| `server-app-tunnel-token` | `prod-vault` | Cloudflare tunnel run token (base64) | prod stack (spec 004) | prod servers (first boot) |
| `server-workers-tunnel-token` | `prod-vault` | Cloudflare tunnel run token (base64) | prod stack (spec 004) | prod servers (first boot) |
| `pons-access-ci` | `prod-vault` | `{"client_id","client_secret"}` of Access service token `prod-ci` | prod stack (spec 004) | pons, CI deploys |

Later briefs add `server-<role>-tunnel-token` (brief 4, uat 5, dev 10), `pons-mysql-admin`
(brief 6) and `pons-betterstack-heartbeat` (brief 9); each `pons-*` addition also extends
`pons_secret_names` in bootstrap in the same PR.

On rotation the secret gets a new version with the new value; the old version is retired.
Readers always read the current version.
