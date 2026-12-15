# Terra

Terraform for everything Applied Intelligent rents from Oracle Cloud (OCI) and Cloudflare, plus
Better Stack monitors, for prod, uat and dev. It stops at the operating system: software on the
servers is `pons`, application code is `fabrica`. Rules: [constitution](.specify/memory/constitution.md).

## Layout

| Path | What |
|---|---|
| `bootstrap/` | Compartments, vaults, state stores, every identity, policy and key ([README](bootstrap/README.md)) |
| `stacks/` | `global`, `prod`, `uat`, `dev` (later briefs) |
| `modules/` | Single-purpose modules, each with a generated README and plan-only tests |
| `.github/workflows/` | `checks`, `plan`, `apply`, `scope-proof`, and scheduled jobs such as `drift`, `dev` and `registry-cleanup` |
| `scripts/` | Test runner, CI helpers, scope proof |
| `docs/` | [Runbook](docs/runbook.md), [GitHub settings](docs/github-settings.md), proofs, ADRs |

## How a change happens

1. Open a pull request. `checks` runs fmt, validate, tflint, trivy, terraform-docs and the
   plan-and-mock tests; `plan` posts a plan for every affected root with read-only credentials.
2. Merge once `checks` passes, then start the apply: **Actions → apply → Run workflow** on `main`,
   choose the root, and type the counts from the plan you reviewed, imports included (for example
   `0 to import, 2 to add, 0 to change, 0 to destroy`). Starting it is the approval; it re-plans and applies
   only if the counts match. Nothing is applied from a laptop after the
   first bootstrap run.

## Checks and tests locally

```bash
pre-commit run --all-files     # fmt, validate, tflint, trivy, terraform-docs
scripts/run-tests.sh           # terraform test on every root and module; no credentials allowed
```

## Rotating keys

Yearly, and **immediately** on suspected exposure: rotate first, before anything else
([runbook](docs/runbook.md#key-exposure)). Rotation needs no code change beyond what is listed.

| Key | Holder | How |
|---|---|---|
| OCI API key (`terraform-*`, `dev-operator`) | GitHub environment | Generate a new pair (bootstrap README "Keys"); PR adding `bootstrap/keys/<id>-<yyyymm>.pub.pem`; apply; replace `OCI_PRIVATE_KEY` and `OCI_FINGERPRINT` in the holder; PR removing the old `.pub.pem`; apply. A user holds at most 3 keys. |
| OCI API key of `pons` (production only) | pons's GitHub environments `staging`, `prod`, `shared` | As above, with `<id>` = `pons`; replace it in all three, then run `scripts/scope-proof.sh pons`. `pons-uat-dev` is not involved. |
| OCI API key of `pons-uat-dev` (uat and dev only) | pons's GitHub environments `uat`, `dev` | As above, with `<id>` = `pons-uat-dev`; replace it in both, then run `scripts/scope-proof.sh pons-uat-dev`. No production credential is involved. |
| Login keys `pons-ci` (production) and `pons-ci-uat-dev` (uat and dev) | pons's GitHub environments `staging`, `prod`, `shared`; and `uat`, `dev` | New pair; PR replacing the `.pub` in `stacks/prod/keys/`, or in both `stacks/uat/keys/` and `stacks/dev/keys/`; pons swaps it on running servers, because terra sets login keys only at creation ([runbook](docs/runbook.md#login-key-rotate)). Neither rotation involves the other key. |
| Media-storage S3 keys (`app-storage-prod`, `app-storage-staging`) | prod vault (`pons-media-prod-s3`, `pons-media-staging-s3`), read by pons | Run `apply` (workflow_dispatch, root `bootstrap`) with `replace` = `module.identity["app-storage-<env>"].oci_identity_customer_secret_key.this[0]`; the same apply revokes the old key and writes a new version of the vault secret; re-run pons so the apps pick it up. No person sees either key. At most 2 keys per user ([runbook](docs/runbook.md#media-key-rotate)). |
| Cloudflare tokens (`everyday`, `global-plan`, `bootstrap-plan`, `r2-backup-*`, `pages-deploy`) | GitHub env / prod vault / fabrica | Run `apply` with `replace` = `module.cloudflare_token["<name>"].cloudflare_account_token.this`; R2 keys update in the vault; copy `everyday` / `global-plan` / `bootstrap-plan` / `pages-deploy` from `terraform output -raw` into their holder (`global-plan` goes to three secrets: see docs/github-settings.md). |
| Registry tokens (`registry-publish`, `registry-fetch`) | prod vault (`registry-publish`, copied by the owner into fabrica; `pons-registry-fetch`, read by pons) | Change the GitHub variable `REGISTRY_PUBLISH_TOKENS` or `REGISTRY_FETCH_TOKENS`, apply `bootstrap`, let fabrica or pons take the new token, then remove the old label ([runbook](docs/runbook.md#registry-token-rotate)). No gap and no code change. At most 2 per user. They do not rotate on their own. |
| OCI API key of `registry-cleanup` | GitHub environment `registry-cleanup` | As for the other OCI API keys, with `<id>` = `registry-cleanup`. |
| Alert mail credential (`alert-mail`) | prod vault (`pons-alert-mail-smtp`), read by pons | Change the GitHub variable `ALERT_MAIL_CREDENTIALS`, apply `bootstrap`, let pons read it again, then remove the old label ([runbook](docs/runbook.md#alert-mail-rotate)). No gap and no code change; no person sees it. At most 2 per user. It does not rotate on its own. |
| Token-creator | `identity-apply` | Roll it in the Cloudflare dashboard; update `CLOUDFLARE_API_TOKEN` in `identity-apply`. |

A `replace` run has no pull-request plan to copy counts from: start it with `reviewed_plan` =
`0 to import, 0 to add, 0 to change, 0 to destroy`. It refuses and shows the real plan in its job summary;
check it, then start it again with those counts.

Issued keys and tokens, except the alert mail credential and the registry tokens, also rotate on their own after 365 days: the yearly replacement appears in
a reviewed bootstrap plan. `terraform output key_inventory` lists every key with its created and
rotate-by dates.
