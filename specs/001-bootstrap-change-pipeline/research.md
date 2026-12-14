# Research: Bootstrap and the Change Pipeline

**Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md) | **Date**: 2026-12-06

Each entry: Decision, Rationale, Alternatives considered. Items marked **VERIFY** are settled as
designs but name a provider behaviour that the first implementation task must confirm against the
registry docs or a `plan`, with the stated fallback if it does not hold.

---

## R1. Toolchain and pinning

- **Decision**: Terraform `~> 1.14` (the newest 1.x at implementation, at least 1.12 for the
  native `oci` backend), recorded in `.terraform-version`. Providers: `oracle/oci ~> 9.15`,
  `cloudflare/cloudflare ~> 5.30`, `hashicorp/time ~> 0.14`, each pinned to the minor that
  `terraform init` resolves on day one. `.terraform.lock.hcl` committed per root with
  `linux_arm64` and `linux_amd64` hashes. Check tools pinned in `.pre-commit-config.yaml`
  (`antonbabenko/pre-commit-terraform` hooks) and in CI by exact version.
- **Rationale**: Constitution Technical Constraints; FR-004 (local and CI results match).
- **Alternatives**: OpenTofu (rejected: the constitution names Terraform and the `oci` backend
  ships in Terraform); unpinned tools (rejected: FR-004).

## R2. Repository checks (FR-001, FR-002, FR-004)

- **Decision**: pre-commit runs `terraform_fmt`, `terraform_validate`, `terraform_tflint`,
  `terraform_trivy` and `terraform_docs` (check mode: fails if a README would change). The same
  `pre-commit run --all-files` runs in `checks.yml` on every push and pull request, with no cloud
  credentials. tflint uses the `terraform` ruleset in `all` preset (typed and documented
  variables, unused declarations, pinned versions). Trivy runs `config` with
  `--severity HIGH,CRITICAL --exit-code 1`; accepted findings live in `.trivyignore.yaml`, each
  with a `statement` reason (FR-002).
- **Rationale**: Exactly the five checks the constitution lists; one entrypoint for laptop and CI.
- **Alternatives**: checkov (rejected: trivy is named by the constitution); separate CI steps per
  tool (rejected: drifts from the local hook versions).

## R3. Automated tests on plans and mocks only (FR-003)

- **Decision**: Native `terraform test` with `mock_provider` blocks for `oci`, `cloudflare` and
  `time`, every `run` block using `command = plan`. Tests live in `modules/<m>/tests/*.tftest.hcl`
  and `bootstrap/tests/*.tftest.hcl`. The bootstrap test overrides the backend (tests ignore the
  backend) and asserts security invariants over the planned policy statements and buckets:
  no `all-resources in tenancy` for any non-owner group; the everyday group has no identity
  family (`users`, `groups`, `dynamic-groups`, `policies`, `compartments`, `api-keys`); every
  state bucket is `NoPublicAccess` with versioning `Enabled`; every taggable resource has `env`,
  `stack`, `managed_by`. CI runs the tests with every `OCI_*`/`CLOUDFLARE_*` variable unset and
  an unroutable proxy, so any real API call fails the job (SC-003).
- **Rationale**: Built-in, needs no extra language; mocks make credentials impossible to need.
- **Alternatives**: Terratest (rejected: Go, and it creates real resources); OPA/conftest on plan
  JSON (rejected for now: a second policy language; reconsider if assertions grow unwieldy).

## R4. Where the state stores live and who can reach them (FR-006, FR-007)

- **Decision**: A fourth compartment `terraform`, a **sibling** of `ai` under the tenancy root,
  holds three buckets: `terraform-state` (stacks: global, prod, dev), `terraform-state-bootstrap`
  and `terraform-state-uat`. Each: `access_type = NoPublicAccess`, `versioning = Enabled`,
  `object_events_enabled = false`, no pre-authenticated requests. Access is granted per bucket
  with `where target.bucket.name = '<name>'` on `manage objects` and `read buckets`, so no
  compartment-wide object right ever covers a state store.
- **Rationale**: If the stores sat inside `ai`, any right over `ai` would reach bootstrap state.
  A sibling compartment means only explicit per-bucket statements reach them.
- **Alternatives**: one bucket with prefixes (rejected: OCI policies cannot scope by object name
  reliably, so uat would reach prod state); root compartment (rejected: harder to reason about).
- Locking: the `oci` backend writes a `<key>.lock` object with a conditional put; each store
  holds its own locks. Previous versions are kept indefinitely (state is a few KB; no lifecycle
  rule, which would need an extra service policy).

## R5. Identity model and policy shape (FR-010 to FR-017, FR-022)

- **Decision**: One user + one group per identity (policies name groups, so a key swap or a
  second member never changes a policy). Users get only the credential type they use, via
  `oci_identity_user_capabilities_management` (no console password, no auth tokens, no SMTP;
  API keys only for CI identities; customer secret keys only for media-storage users). Policies
  name explicit resource families, never `all-resources` above a single environment compartment.

  | Identity (group) | Rights |
  |---|---|
  | `terraform-ci` (everyday, apply) | `manage` network, instance, volume, object, mysql, secret-family, vaults, keys, alarms, ons, metrics, bastion families in `ai:prod` and `ai:dev`; `manage budgets` and `inspect compartments` in tenancy; `read objectstorage-namespaces`; objects in bucket `terraform-state` only. No identity families anywhere. |
  | `terraform-ci-plan` (everyday, plan) | `read` the same families; `inspect compartments`; read/write objects in `terraform-state` (lock objects need write; see R7). |
  | `terraform-identity` (bootstrap, apply) | `manage users, groups, dynamic-groups, policies, compartments` in tenancy, guarded `where target.group.name != 'Administrators'` and `target.policy.name != 'Tenant Admin Policy'`; `manage vaults, keys, secret-family` in `ai` tree; `manage buckets, objects, ons, alarms` in `terraform`; objects in `terraform-state-bootstrap`. |
  | `terraform-identity-plan` (bootstrap, plan) | `inspect`/`read` on the same; objects in `terraform-state-bootstrap`. |
  | `terraform-uat` | `manage all-resources in compartment ai:uat`; `inspect compartments in tenancy`; `read objectstorage-namespaces`; objects in `terraform-state-uat` only. |
  | `dev-operator` | `read instances in compartment ai:dev`; `use instances in compartment ai:dev where request.permission = 'INSTANCE_POWER_ACTIONS'`; `manage alarms in compartment ai:dev` except `ALARM_MOVE`; `read metrics in compartment ai:dev` (spec 010 research R3; widened 2026-12-11). |
  | `app-storage-prod` / `app-storage-staging` | `read buckets` and `manage objects` in `ai:prod` where `target.bucket.name = 'ai-media-prod'` (resp. `ai-media-staging`). |
  | `pons` | `read secret-bundles in compartment ai:prod` where `target.secret.name` is one of a variable list (`pons_secret_names`); see R11 for inventory. Production only (amended by spec 011). |
  | `pons-uat-dev` | `read secret-bundles` in `ai:uat` and `ai:dev` where `target.secret.name = 'pons-access-ci'`; see R11 for inventory (spec 011). |
  | dynamic groups `prod-servers`, `uat-servers`, `dev-servers` | matching rule `instance.compartment.id = <env compartment id>`; `read secret-bundles in compartment ai:<env>` where `target.secret.name = /server-*/` (own vault only). |

- **Rationale**: the everyday credential never sees `ai:uat`, the `terraform` compartment or any
  identity family, so a leak cannot create users, change policies or read other state (US4).
  The identity credential is the root of trust and is protected by approval on plan *and* apply.
- **Alternatives**: `manage all-resources in compartment ai` for everyday (rejected: it includes
  `policies` and `compartments` inside `ai`, which is identity power); identity-domain native
  resources `oci_identity_domains_*` (kept as fallback, see VERIFY).
- **VERIFY (V1)**: in an identity-domain tenancy, the legacy `oci_identity_user/group/
  dynamic_group` resources act on the Default domain and are authorised by the IAM policy
  `manage users/groups in tenancy`. Fallback: grant the identity user the Default domain's
  *User Administrator* role via `oci_identity_domains_*` and record it in data-model.md.
- **VERIFY (V2)**: the `target.group.name` / `target.policy.name` guard conditions are accepted
  for those permissions. Fallback: drop the guard and record the residual risk in Complexity
  Tracking.
- **VERIFY (V3)**: pattern matching (`/server-*/`) on `target.secret.name`. Fallback: an explicit
  per-env list variable.

**Verification outcomes (2026-12-06, tasks T006–T009)** — from the OCI IAM, Vault and Object
Storage policy references and the Cloudflare R2 docs:

- **V1 — open.** The docs map `manage users/groups/dynamic-groups` to the create permissions and
  state that IAM evaluates policies and identity-domain administrator roles together, but do not
  say whether a tenancy policy alone covers the Default domain. Kept: legacy `oci_identity_*`
  resources and IAM policies. Confirmed or refuted by the first `identity-apply` run (a change to
  a user); fallback unchanged (grant `terraform-identity` the Default domain's User Administrator
  role, recorded in data-model.md).
- **V2 — confirmed.** `target.group.name` (not on ListGroups) and `target.policy.name` (not on
  ListPolicies) are documented condition variables. Kept, as accident guards only.
- **V3 — fallback taken.** `target.secret.name` exists (type String) for secrets and secret
  bundles, but pattern matching is documented only for Object Storage variables. Servers therefore
  get `read secret-bundles in compartment ai:<env>` with no name condition: the environment
  compartment holds only that environment's vault, so the isolation (FR-016) is unchanged. pons
  keeps the `any {target.secret.name = '…', …}` list form (the `any {}` form is documented).
- **V4 — partly confirmed.** R2 S3 credentials: access key id = token id, secret = SHA-256 of
  the token value; bucket resource `com.cloudflare.edge.r2.bucket.<account>_default_<bucket>`;
  bucket permission groups `Workers R2 Storage Bucket Item Read` / `… Item Write`. The provider
  resource/data-source names (`cloudflare_account_token`,
  `cloudflare_account_api_token_permission_groups_list`) are checked against the provider schema
  when the providers are installed; permission-group names for the everyday token are resolved by
  name at plan time and fail the plan if a name is wrong.
- **New: object-name conditions.** `target.object.name` exists for objects (String and Patterns,
  e.g. `'*.pdf'`), and Terraform's `oci` backend names its lock object `<state key>.lock`
  (`lockFileSuffix = ".lock"` in `internal/backend/remote-state/oci`). Plan identities therefore
  get `read objects` plus `manage objects … where all {target.bucket.name = '<store>',
  target.object.name = '*.lock'}`: they can take the lock but can no longer overwrite state.
  This removes the residual risk recorded in R7.
- **New: `bootstrap-plan` Cloudflare token.** Refreshing issued tokens in a bootstrap plan needs a
  Cloudflare credential. Rather than giving the token-creator to `identity-plan`, bootstrap issues
  a read-only token (`Account API Tokens Read`) held in `identity-plan`.

## R6. Environment compartments and vaults (FR-005, FR-005a, FR-019)

- **Decision**: bootstrap creates `ai`, `ai/prod`, `ai/uat`, `ai/dev` (with
  `enable_delete = false`) and, in each environment compartment, one `DEFAULT` (virtual) vault
  `<env>-vault` with one `SOFTWARE` master key `<env>-secrets-key`. Other stacks find them with
  data sources filtered by display name; none reads bootstrap state.
- **Rationale**: clarification Q2; virtual vaults and software keys are Always Free (150 secrets).
- **Alternatives**: HSM keys (free up to 20 versions, but no benefit here and a counted limit).

## R7. CI credentials: plan vs apply, and approval environments (FR-023 to FR-027)

- **Decision**: GitHub Actions with six GitHub Environments, each holding exactly one credential:

  | Environment | Credential | Required reviewer | Deployment branches |
  |---|---|---|---|
  | `everyday-plan` | `terraform-ci-plan` key | none | any (same-repo only) |
  | `everyday-apply` | `terraform-ci` key + everyday Cloudflare token | owner | `main` |
  | `identity-plan` | `terraform-identity-plan` key | owner | any (same-repo only) |
  | `identity-apply` | `terraform-identity` key + Cloudflare token-creator | owner | `main` |
  | `uat` | `terraform-uat` key | none (trigger is approval, constitution VI) | any |
  | `dev-operator` | `dev-operator` key | none | `main` |

  A pull request can only reach `*-plan` and `uat`; deployment-branch rules make `*-apply`
  unreachable from any branch but `main`, even if a branch edits the workflow file (FR-026).
  Fork PRs get `checks.yml` only (`if: head.repo == repo`). The bootstrap plan needs an approval
  click because bootstrap state holds issued keys.
- **Rationale**: a pull request needs a posted plan (FR-023) but must never hold a credential
  that can change anything (FR-026). Read-only plan identities give both.
- **Spec delta (D1)**: the spec lists three CI identities; this adds two read-only plan
  identities. They widen nothing and are what makes FR-023 and FR-026 compatible.
- **Residual risk (resolved)**: the plan identities can write only `*.lock` objects in their own
  store (see the verification outcomes under R5), so a branch cannot overwrite state.
- **Alternatives**: one credential per tier used for plan and apply (rejected: an unmerged branch
  would hold a write credential); `-lock=false` plans with read-only object access (rejected:
  constitution VI); GitHub OIDC federation to OCI (attractive: no long-lived keys; deferred until
  the OCI workload-identity token exchange is proven with the Terraform provider and backend; a
  candidate ADR).
- Concurrency: each workflow sets `concurrency: tfstate-<stack>` with `cancel-in-progress: false`
  in addition to the backend lock; the lock proof (FR-028a) is run without it.

## R8. First run and moving bootstrap state (FR-008)

- **Decision**: `bootstrap/backend.tf` is absent on the first run. The owner runs `init`,
  `plan`, `apply` with their own administrator profile and a public key file for each CI
  identity. They then add `backend "oci"` (bucket `terraform-state-bootstrap`, key
  `bootstrap/terraform.tfstate`, credentials as partial config) and run
  `terraform init -migrate-state`. They open the PR with the backend block; the `identity-plan`
  job must show zero changes; only then are `terraform.tfstate*` files on the laptop deleted.
- **Rationale**: backend migration is not a `terraform state` subcommand (constitution I).
- **Alternatives**: create the bucket by hand first (rejected: manual resource); keep local
  state in a password manager as the guide suggests (rejected by the spec).

## R9. Keys, tokens and rotation (FR-018, FR-020, FR-021, FR-029, FR-030)

- **Decision**:
  - **OCI API keys** (CI, uat, dev-operator, pons): the owner generates each key pair locally; the
    public half is committed under `bootstrap/keys/<identity>-<yyyymm>.pub.pem` and registered
    with `oci_identity_api_key`; the private half goes straight into the GitHub Environment
    secret (and the pons repo for pons) and is then deleted locally. Rotation = PR adding a new
    `.pub.pem`, apply, swap the GitHub secret, PR removing the old one (limit 3 keys per user;
    procedure checks it). Private keys never enter state.
  - **Media-storage keys**: `oci_identity_customer_secret_key` per user (limit 2), written by
    bootstrap as secret `pons-media-<env>-s3` in the prod vault (JSON: access key id, secret).
  - **Cloudflare**: provider authenticated with the token-creator (hand-made once, account-owned,
    permission *Account API Tokens Write* plus the permissions it delegates). It issues account
    tokens: `everyday` (zones/DNS/settings, registrar, R2 admin, Pages, Tunnel, Access — exact
    list grows by PR with each brief), `r2-backup-prod` / `r2-backup-staging` (R2 object
    read/write on one bucket each; S3 access key id = token id, secret = SHA-256 of the token
    value) written as `pons-r2-backup-<env>` in the prod vault, and `pages-deploy` (Pages edit
    only) as a sensitive output.
  - **Schedule**: every issued key/token carries a `time_rotating` (365 days) in
    `replace_triggered_by`, so the yearly rotation appears in a reviewed plan; immediate rotation
    is the `identity-apply` workflow's `replace` input (a resource address passed as `-replace`),
    still plan-then-approve. Output `key_inventory` lists each key, consumer, created and
    rotate-by dates (FR-030).
- **Rationale**: no private key ever in state; rotation reviewed like any change; consumers that
  read vaults pick up new values with no copy step.
- **VERIFY (V4)**: v5 resource names `cloudflare_account_token` and the permission-group data
  source; R2 bucket resource string `com.cloudflare.edge.r2.bucket.<account>_default_<bucket>`.
- **Residual**: Cloudflare Pages edit cannot be limited to named projects; the deploy token can
  touch any Pages project in the account.

## R10. Alerting for new resources (constitution X)

- **Decision**: bootstrap creates ONS topic `bootstrap-alerts` in `terraform` with the owner's
  email subscription, and one storage alarm per state bucket (`StoredBytes` above 1 GB, severity
  `WARNING`), each naming `docs/runbook.md#state-store-growth`. Vaults have no useful storage
  metric, so `docs/runbook.md` documents cancelling a scheduled vault deletion instead. OCI Audit
  (always on, free) records every identity change.
- **Rationale**: constitution X requires a storage alarm for each new bucket. Free (ONS email
  and alarms within free allowances).

## R11. pons inventory access (open spec delta D2)

- **Finding**: constitution VIII hands servers to pons by tags, read through the `oracle.oci.oci`
  dynamic inventory, which needs `read instances` and `read vnics` (and `inspect compartments`).
  FR-017 grants pons only named secrets.
- **Decision (pending owner confirmation)**: pons also gets `read instance-family` and
  `read virtual-network-family` in `ai:prod`, `ai:uat`, `ai:dev` and `inspect compartments in
  tenancy`. FR-017 should be amended to say so.
- **Amended by spec 011**: `pons` keeps `ai:prod` only; `pons-uat-dev` has the same reads in `ai:uat` and
  `ai:dev`.

## R12. Scope proof and lock proof (FR-028)

- **Decision**: a `workflow_dispatch` workflow `scope-proof.yml` with one job per environment,
  each running `scripts/scope-proof.sh <identity>` with the OCI CLI: each case is one *denied*
  read or create outside scope and one *allowed* read inside scope (never a write). A create that
  unexpectedly succeeds is deleted at once and fails the job. Results go to the job summary and
  are committed as `docs/proofs/0001-bootstrap-scope.md`. The lock proof is run by the owner
  locally: two `plan`s on `bootstrap` started together; the second must wait or fail with
  "Error acquiring the state lock". Public-access proof: anonymous `curl` of each bucket's object
  URL returns 404/401; versioning proof: upload a dummy object twice in a scratch prefix of
  `terraform-state-uat`, list versions, delete.
- **Spec delta (D3)**: media-storage and R2 key scope cases need the buckets, created in briefs 7
  and 8; this feature proves only that those keys cannot reach any state store or other
  compartment, and the bucket-to-bucket denial (US4 scenario 5) is proven in those briefs.
- **Rationale**: proof touches real resources, so it is manual and recorded, never part of the
  automated tests (spec Assumptions).

## R13. Manual prerequisites (FR-009) and other boundaries

- GitHub settings (environments, reviewers, branch protection for `main`: PR required, checks
  required, no force push) are set by hand from a README checklist and confirmed in quickstart
  step 0; managing them as code would add a GitHub credential and is out of scope.
- The uat stack reads nothing from `terraform-state`; it finds its compartment and vault by name
  (constitution IV allows but does not require `terraform_remote_state`).
