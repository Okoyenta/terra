# GitHub settings (manual, one-time)

These settings are outside OCI and Cloudflare, so they are set by hand and checked during the
quickstart (research.md R13). Change them only on purpose, and note the change in a PR.

## Branch protection on `main`

Set on 2026-12-15, when the repository became public (before that GitHub's free plan offered none
on a private repository):

- Require a pull request before merging (no approving review: the owner is the only reviewer and
  cannot approve their own pull request).
- Require status check `checks` (shown as `checks / checks`) to pass.
- Block force pushes and deletion; include administrators.

## Actions

- Settings > Actions > General: "Require approval for all outside collaborators" for fork
  workflows; workflow permissions **read-only** by default. Fork pull requests never receive
  secrets, and `plan.yml` and the `uat-required` job run only for branches of this repository.
- Settings > Code security: secret scanning and push protection on (free on a public repository).

The repository is **public** since 2026-12-15, so GitHub-hosted runners cost nothing. Its history
and the plan, apply and drift logs since 2026-12-10 were checked for credentials before the change;
none was found. Every run log is public: never print a secret, and keep plan logs going through
`scripts/plan-comment.sh --redact-only`.

## Environments

Each environment holds exactly one OCI credential (data-model.md Approval environment).

The owner is the required reviewer on the apply environments and on `identity-plan`, so every
apply, and every bootstrap plan, waits for the owner's approval in GitHub after it is started
(set 2026-12-15; constitution VI). `apply.yml` still refuses to apply unless its fresh plan has the
counts typed when it was started.

| Environment | Required reviewer | Deployment branches | Secrets |
|---|---|---|---|
| `everyday-plan` | none | all branches | OCI set for `terraform-ci-plan`; `CLOUDFLARE_API_TOKEN` = `global-plan` token; `CLOUDFLARE_READ_TOKEN` = `global-plan` token; everyday variables |
| `everyday-apply` | owner | `main` only | OCI set for `terraform-ci`; `CLOUDFLARE_API_TOKEN` = `everyday` token; `CLOUDFLARE_READ_TOKEN` = `global-plan` token; everyday variables |
| `identity-plan` | owner | all branches | OCI set for `terraform-identity-plan`; `CLOUDFLARE_API_TOKEN` = `bootstrap-plan` token; bootstrap variables |
| `identity-apply` | owner | `main` only | OCI set for `terraform-identity`; `CLOUDFLARE_API_TOKEN` = token-creator; bootstrap variables |
| `uat` | none (triggering the uat workflow is the approval) | all branches | OCI set for `terraform-uat` |
| `dev-operator` | none | `main` only | OCI set for `dev-operator` |
| `registry-cleanup` | none (the daily schedule is the approval; spec 015 research R5) | `main` only | OCI set for `registry-cleanup`; variable `PROD_COMPARTMENT_ID` = OCID of `ai/prod` (bootstrap output `compartment_ids.prod`; not secret) |

**OCI set** = `OCI_USER_OCID`, `OCI_FINGERPRINT`, `OCI_PRIVATE_KEY`, `OCI_TENANCY_OCID`,
`OCI_REGION`, `OCI_NAMESPACE`.

**Bootstrap variables** (stored as environment **secrets**, not variables: the workflows read `secrets.*`) = `TF_VAR_CLOUDFLARE_ACCOUNT_ID`, `TF_VAR_EVERYDAY_ZONE_IDS` (JSON list,
for example `["abc…"]`), `TF_VAR_ALERT_EMAIL`. `TF_VAR_EVERYDAY_ZONE_IDS` MUST list every zone in
the Cloudflare account (take it from `scripts/cloudflare-inventory.sh`), or the everyday token
cannot apply the zones the global stack adopts (spec 002 FR-019).

**Everyday variables** (also environment **secrets**) = `TF_VAR_CLOUDFLARE_ACCOUNT_ID`, `TF_VAR_ALERT_EMAIL` (the budget's
recipient). The `global-plan` token is read-only (every zone in the account and Registrar, read):
it is the only Cloudflare credential plan and drift jobs hold, and apply jobs use it only to
verify registration settings (spec 002 research.md R6).

The plan environments' deployment-branch rule is "all branches" because pull requests must post a
plan; they hold read-only credentials that can write lock objects only. The apply environments
accept `main` only, so a branch that edits a workflow can still never reach a write credential
(FR-026).

## fabrica's `release` environment (spec 015)

In `Okoyenta/fabrica`, not this repository. `main` only, no reviewer. The owner fills it from the prod
vault secret `registry-publish` (runbook `registry-token-rotate`):

| Name | Kind | Value |
|---|---|---|
| `REGISTRY_USERNAME` | secret | `<namespace>/registry-publish` |
| `REGISTRY_TOKEN` | secret | the auth token |
| `REGISTRY` | variable | `ocir.eu-frankfurt-1.oci.oraclecloud.com` |
| `REGISTRY_PREFIX` | variable | `<namespace>/fabrica/` |

## Labels

- `drift`, colour red (`#d73a4a`), description "Changed outside code; an incident". The drift
  check (`drift.yml`) keeps at most one open issue with this label and comments on it each time it
  finds drift; the owner closes it after recording the cause (docs/runbook.md#drift).

## Repository variables

| Variable | Value | Used by |
|---|---|---|
| `ALERT_MAIL_CREDENTIALS` | JSON list of one or two labels, for example `["1"]`; not secret. Unset means `["1"]`. Set it for the first rotation and never delete it afterwards ([runbook](runbook.md#alert-mail-rotate)) | `plan.yml` and `apply.yml`, root `bootstrap` |
| `REGISTRY_PUBLISH_TOKENS` | JSON list of one or two labels of the `registry-publish` auth tokens; not secret. Unset means `["1"]`. Never delete it once set ([runbook](runbook.md#registry-token-rotate)) | `plan.yml` and `apply.yml`, root `bootstrap` |
| `REGISTRY_FETCH_TOKENS` | the same for `registry-fetch` | `plan.yml` and `apply.yml`, root `bootstrap` |

## Repository secrets

None. Every credential lives in exactly one environment.
