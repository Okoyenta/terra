# Quickstart: bring up bootstrap and prove it

Validation guide for this feature. Details: [data-model.md](./data-model.md),
[contracts/](./contracts/), [research.md](./research.md). Commands use Git Bash on the owner's
laptop. Steps 2–4 change real resources: each needs the owner's explicit go-ahead.

## 0. Prerequisites (manual, README checklist)

- OCI tenancy on Pay As You Go in the chosen home region; owner's own admin profile in
  `~/.oci/config`. Cloudflare account; hand-made account token **token-creator**.
- GitHub: branch protection on `main`; six environments with secrets and reviewers per
  [ci-workflows.md](./contracts/ci-workflows.md).
- Tools at the pinned versions: Terraform, pre-commit, tflint, trivy, terraform-docs, OCI CLI.
- One key pair per API-key identity, generated locally; public halves in `bootstrap/keys/`.

## 1. Checks and tests (no cloud access)

```bash
pre-commit run --all-files
terraform -chdir=bootstrap init -backend=false && terraform -chdir=bootstrap test
for m in modules/*/; do terraform -chdir="$m" init -backend=false && terraform -chdir="$m" test; done
```

Expected: all pass. Then plant one defect of each kind on a throwaway branch (bad indent,
invalid reference, untyped variable, public bucket, stale README, failing assertion): each fails
locally and in `checks.yml` (SC-002).

## 2. First bootstrap run (laptop, owner's profile, local state)

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars   # owner fills in; never committed
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan -out=first.tfplan     # review: only bootstrap resources, 0 destroy
terraform -chdir=bootstrap apply first.tfplan         # owner approves this specific run
```

Expected: 5 compartments, 3 vaults, 3 buckets, 9 users/groups, 3 dynamic groups, policies,
4 Cloudflare tokens, 4 vault secrets, topic and 3 alarms. Confirm the ONS email subscription.

## 3. Move bootstrap state into its store

Add `bootstrap/backend.tf` (bucket `terraform-state-bootstrap`, key
`bootstrap/terraform.tfstate`), then:

```bash
terraform -chdir=bootstrap init -migrate-state -backend-config=<owner partial config>
```

Open the PR with `backend.tf`. Expected: `plan.yml` (after approving `identity-plan`) posts
`No changes.` Only then delete `bootstrap/terraform.tfstate*` and `first.tfplan` locally.

## 4. Put credentials in place

Copy each private key into its GitHub Environment (and pons's repo), the `everyday` Cloudflare
token into `everyday-apply`, the `pages_deploy_token` into fabrica; delete local copies.

## 5. Prove the pipeline (US2, US3)

Open a PR changing one bootstrap description. Expected: plan comment shows `1 to change`; after
merge, nothing is applied until the owner starts `apply.yml` with `reviewed_plan` =
`0 to add, 1 to change, 0 to destroy`; starting it with other counts applies nothing.

## 6. Prove the lock (FR-028a, SC-005)

In two terminals, at the same time:

```bash
terraform -chdir=bootstrap plan -lock-timeout=0s
```

Expected: one succeeds; the other fails with `Error acquiring the state lock` naming the holder.
Repeat with `-lock-timeout=2m`: the second waits, then runs.

## 7. Prove the stores (FR-028b, SC-006)

- Anonymous: `curl -s -o /dev/null -w '%{http_code}' https://objectstorage.<region>.oraclecloud.com/n/<ns>/b/<bucket>/o/`
  for each bucket → `404` (or `401`).
- Versioning: in `terraform-state-uat`, upload `proof/v.txt` twice, `oci os object list-object-versions`
  shows two versions; delete the proof object versions.

## 8. Prove the scopes (FR-028c, SC-004)

Run `scope-proof.yml` (approve the gated jobs). Expected: every case passes, including at least:

| Identity | Must be denied | Must be allowed |
|---|---|---|
| everyday | create user; read `terraform-state-bootstrap`; read `terraform-state-uat`; list in `ai:uat` | read `terraform-state`; list instances in `ai:prod` |
| identity-plan | write any bucket other than its store; create user | read users |
| uat | read `terraform-state`; list in `ai:prod` | read `terraform-state-uat`; list in `ai:uat` |
| dev-operator | update instance metadata; list in `ai:prod` | list instances in `ai:dev` |
| pons | read a secret not in `pons_secret_names`; list objects in any bucket | read `pons-media-prod-s3` |
| media-storage (S3 key) | list any state bucket | (bucket cases in briefs 7 and 8, delta D3) |
| anonymous | list or read any state store | — |

Commit the job summary as `docs/proofs/0001-bootstrap-scope.md`.

## 9. Rotation drill (US5, SC-007)

Rotate the `terraform-ci-plan` key (new `.pub.pem` PR → apply → swap secret → removal PR) and one
issued token (`apply.yml` with `replace`). Expected: under 30 minutes each, consumers keep working,
old key rejected.
