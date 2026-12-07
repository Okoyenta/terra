# GitHub settings (manual, one-time)

These settings are outside OCI and Cloudflare, so they are set by hand and checked during the
quickstart (research.md R13). Change them only on purpose, and note the change in a PR.

## Branch protection on `main`

Not available: GitHub's free plan has no branch protection on private repositories (constitution VI,
Active Exception). Until then, by discipline: change `main` only by pull request, and merge only
when `checks` has passed. When the repository can use it, set:

- Require a pull request before merging.
- Require status check `checks / checks` to pass.
- Block force pushes and deletion; include administrators.

## Actions

- Settings > Actions > General: "Require approval for all outside collaborators" for fork
  workflows; workflow permissions **read-only** by default.

## Environments

Each environment holds exactly one OCI credential (data-model.md Approval environment).

Required reviewers are not available on this repository's plan (constitution VI, Active
Exception): no environment has one. Applies are approved by starting `apply.yml` by hand with the
reviewed plan's counts. Restore the reviewers marked "(owner)" when the plan allows.

| Environment | Required reviewer | Deployment branches | Secrets |
|---|---|---|---|
| `everyday-plan` | none | all branches | OCI set for `terraform-ci-plan` |
| `everyday-apply` | none (owner) | `main` only | OCI set for `terraform-ci`; `CLOUDFLARE_API_TOKEN` = `everyday` token |
| `identity-plan` | none (owner) | all branches | OCI set for `terraform-identity-plan`; `CLOUDFLARE_API_TOKEN` = `bootstrap-plan` token; bootstrap variables |
| `identity-apply` | none (owner) | `main` only | OCI set for `terraform-identity`; `CLOUDFLARE_API_TOKEN` = token-creator; bootstrap variables |
| `uat` | none (triggering the uat workflow is the approval) | all branches | OCI set for `terraform-uat` |
| `dev-operator` | none | `main` only | OCI set for `dev-operator` |

**OCI set** = `OCI_USER_OCID`, `OCI_FINGERPRINT`, `OCI_PRIVATE_KEY`, `OCI_TENANCY_OCID`,
`OCI_REGION`, `OCI_NAMESPACE`.

**Bootstrap variables** = `TF_VAR_CLOUDFLARE_ACCOUNT_ID`, `TF_VAR_EVERYDAY_ZONE_IDS` (JSON list,
for example `["abc…"]`), `TF_VAR_ALERT_EMAIL`.

The plan environments' deployment-branch rule is "all branches" because pull requests must post a
plan; they hold read-only credentials that can write lock objects only. The apply environments
accept `main` only, so a branch that edits a workflow can still never reach a write credential
(FR-026).

## Repository secrets

None. Every credential lives in exactly one environment.
