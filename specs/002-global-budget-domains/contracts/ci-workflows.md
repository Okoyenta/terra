# Contract: CI changes (drift check, counts, apply root, credentials)

Extends `specs/001-bootstrap-change-pipeline/contracts/ci-workflows.md`.

## `scripts/plan-comment.sh` — counts line (R8)

- Output counts are `N to import, N to add, N to change, N to destroy`. When a plan has no imports
  the line reads `0 to import, …`; when it says `No changes.`, all four are 0.
- `$GITHUB_OUTPUT` `counts` carries the same four-number line.
- Redaction is unchanged (DNS `content` values show as `(redacted)`).

## `.github/workflows/apply.yml`

- `root` choices: `[bootstrap, global]`.
- `reviewed_plan` must match `N to import, N to add, N to change, N to destroy`. A three-number
  value is refused with an error naming the expected format. The job applies only when all four
  numbers equal the fresh plan's numbers.
- The global job additionally gets `TF_VAR_cloudflare_read_token` from `CLOUDFLARE_READ_TOKEN`.

## `.github/workflows/plan.yml`

- Unchanged logic. The everyday-plan environment now holds `CLOUDFLARE_API_TOKEN` = the
  `global-plan` read-only token, plus `TF_VAR_cloudflare_read_token` set from the same secret.

## `.github/workflows/drift.yml` (new)

| Item | Value |
|---|---|
| Triggers | `schedule: cron "17 3 * * 1"`; `workflow_dispatch` |
| Roots | matrix `[global]` (prod is added by its brief) |
| Environment | `everyday-plan` (read-only OCI and Cloudflare credentials only) |
| Permissions | `contents: read`, `issues: write` |
| Concurrency | `tfstate-<root>`, never cancel in progress |
| Plan | `plan -input=false -no-color -lock-timeout=5m -detailed-exitcode -out=tfplan`; never `-lock=false` / `-target` |
| Exit 0 | job succeeds; no issue is opened, edited or commented |
| Exit 2 | body = `plan-comment.sh` output; comment on the open `drift` issue, or create `Drift detected` with label `drift`; job fails |
| Exit 1 | body = the plan's error text passed through the same redaction; same issue handling; job fails |
| Cleanup | credentials and plan files are removed `if: always()` |

Exactly one open `drift` issue at any time. Lookup is `gh issue list --label drift --state open
--limit 1`.

## GitHub environment secrets (docs/github-settings.md)

| Environment | Added |
|---|---|
| `everyday-plan` | `CLOUDFLARE_API_TOKEN` = `global-plan` token; `CLOUDFLARE_READ_TOKEN` = same; `TF_VAR_CLOUDFLARE_ACCOUNT_ID`; `TF_VAR_ALERT_EMAIL` |
| `everyday-apply` | `CLOUDFLARE_READ_TOKEN` = `global-plan` token; `TF_VAR_CLOUDFLARE_ACCOUNT_ID`; `TF_VAR_ALERT_EMAIL` |

## bootstrap credential change (FR-019, FR-020; R6)

- `everyday_zone_ids` lists every adopted zone (secret `TF_VAR_EVERYDAY_ZONE_IDS` in identity
  environments).
- New token key `global-plan`: zone `Zone Read`, `DNS Read`, `Zone Settings Read` on
  `com.cloudflare.api.account.zone.*` within the account; account Registrar read. Delivered to
  `everyday-plan` and `everyday-apply` (`key_consumers` updated).
- This is applied through `identity-apply` **before** the global adoption apply.
