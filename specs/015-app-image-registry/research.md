# Research: App Image Registry

**Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md) | **Date**: 2026-12-15

Sources were read on 2026-12-15 (listed at the end). Items marked **verify** could not be settled from
documentation; each has a check on the first real run (V1–V8) and a fallback.

## R1. Provider: Oracle Container Registry in `ai/prod`

- **Decision**: Oracle Cloud Infrastructure Container Registry (OCIR), Frankfurt, one private repository
  per app named `fabrica/<app>`, all in compartment `ai/prod`.
- **Rationale**: no new supplier or account; private by default; standard OCI distribution protocol
  (constitution IX: the same images move to any registry); Oracle states that servers in a VCN in the
  same region reach it privately through the service gateway, which prod already routes to.
- **Alternatives**: GitHub Packages (free plan: 500 MB stored, 1 GB transfer a month, too small);
  Cloudflare R2 behind a self-hosted registry (a server process to run, against XI); Docker Hub (a new
  supplier, one free private repository).

## R2. Cost

- **Facts**: the registry service itself is free; "you are charged for stored images, as shown in the
  Cloud Price List", which Oracle's product page says is the Object Storage Standard rate (about 0.0255
  USD per GB-month). The 500 GB in pons's guide is a service limit ("up to 500 repositories … a maximum of
  500 GB in total"), not a free amount. The Always Free list names 20 GB of Object Storage and does not
  mention the registry. Outbound transfer is free to 10 TB a month; pulls from prod go over the service
  gateway and are not internet egress.
- **Decision**: **0 USD expected.** Plan for the worst free reading: registry storage counts against the
  20 GiB Object Storage allowance shared with `ai-media-prod`, `ai-media-staging` and the state stores.
  The combined check (R8) warns at 16 GiB. Even fully outside any allowance, one app at 5 kept versions of
  ~300 MB is about 1.5 GB, i.e. about 0.04 USD a month, and the tenancy budget alerts at 1 USD.
- **V1 (verify)**: the day after the first push, the cost report for `ai/prod` shows no registry charge.
  If it does, the spec's cost line is corrected in the proof PR and the owner decides (ADR) before a
  second app is added.

## R3. The two credentials: auth tokens on two dedicated identities

- **Facts**: `docker login` (and any OCI-distribution client) uses user name
  `<namespace>/<user>` (identity domains: `<namespace>/<domain>/<user>`) and an **auth token** as
  password. A user may hold **two** auth tokens. The bootstrap module `ci-identity` today forces
  `can_use_auth_tokens = false` on every identity, by design.
- **Decision**: two new identities in bootstrap, each with the auth-token capability only (no API key,
  console password, S3 or SMTP):
  - `registry-publish`: publishes; token in the prod vault as `registry-publish` (no `pons-` prefix, so
    neither pons nor any server identity may read it; R6).
  - `registry-fetch`: fetches; token in the prod vault as `pons-registry-fetch`, added to
    `pons_secret_names`.
  `ci-identity` gains `auth_tokens` (labels) and `auth_token_secret`, exactly like `smtp_credentials` /
  `smtp_secret` (spec 012). Every other identity keeps auth tokens off, and the bootstrap invariants
  assert it.
- **V2 (verify)**: the login user name form for our tenancy (Default identity domain). The proof logs in
  with `<namespace>/<user>` first, then the domain form; the secret records the one that works.
- **Alternatives**: one identity with two tokens (cannot separate rights: rights are per group); API-key
  based login (OCIR accepts only auth tokens for registry login).

## R4. Rights: what each verb gives, and the delete problem

- **Facts** (policy reference for `repos`): `inspect` = REPOSITORY_INSPECT; `read` adds REPOSITORY_READ;
  `use` adds nothing; `manage` adds REPOSITORY_CREATE, REPOSITORY_DELETE, REPOSITORY_UPDATE,
  REPOSITORY_MANAGE. Pull = REPOSITORY_READ. Push to an existing repository = REPOSITORY_READ +
  REPOSITORY_UPDATE. Creating a repository = REPOSITORY_CREATE. **Deleting an image
  (`DeleteContainerImage`) and removing a version (`RemoveContainerVersion`) are REPOSITORY_UPDATE**, the
  same permission as a push. Deleting a repository is REPOSITORY_DELETE; making it public is
  REPOSITORY_MANAGE. Supported conditions: `target.repo.name`, `request.permission`, and the general
  variables (which include `request.operation`).
- **Decision**:
  - `registry-fetch`: `read repos in compartment ai:prod where target.repo.name = /fabrica*/`.
  - `registry-publish`: the fetcher's `read repos ... where target.repo.name = /fabrica*/` (login and
    pull), plus `manage repos in compartment ai:prod where all {target.repo.name = /fabrica*/,
    request.permission = 'REPOSITORY_UPDATE', request.operation != 'DeleteContainerImage',
    request.operation != 'RemoveContainerVersion', request.operation != 'RestoreContainerImage'}`.
    First applied as one statement with `any {INSPECT, READ, UPDATE}` inside it. Oracle refused the
    publisher's login (2026-12-15) while the fetcher logged in; the statement was split (#97) on the
    guess that a login has no operation and the `!=` conditions made it false. **The split did not fix
    the login**: with the fetcher's exact read statement, the publisher was still refused, also after 30
    minutes without attempts. The cause was the first token: a new token (label 2, rotation run
    49657621272) logged in at once with the same user, name and policy (task T046). Why Oracle refused
    token 1 is unknown. The split is kept: its rights are the same.
    No REPOSITORY_CREATE, so a push to an unlisted app fails (FR-002, US1-2); no DELETE or MANAGE, so it
    can neither delete a repository nor make one public.
- **V3 (verify, the riskiest item)**: that the `request.operation` exclusions refuse a delete through
  both Oracle's API and the registry protocol, and still allow a push and a tag move. If the registry
  protocol's delete is not covered by any operation name, or the exclusions break a push:
  **fallback** — keep the permission rule without the operation exclusions, record a constitution
  exception in Complexity Tracking ("the publishing credential can delete versions; Oracle keeps a
  deleted image restorable for 48 hours and pons runs by fingerprint"), and return FR-007's "MUST NOT
  delete" to the owner for a decision before PR 2 merges.
- **V3 result (2026-12-26, `scripts/registry-proof.sh`)**: the exclusions break the push. With token 2
  the publisher logs in, but every push is refused (`DENIED: ... not authorized` on
  `POST /v2/<namespace>/fabrica/pons-test/blobs/uploads/`): a registry-protocol request carries no
  `request.operation`, so each `request.operation != ...` condition is false and so is the whole `all`.
  The same cause the split of #97 guessed for the login. The fallback applies: the push statement keeps
  `target.repo.name` and `request.permission = 'REPOSITORY_UPDATE'` only. What still holds: no
  REPOSITORY_CREATE, DELETE or MANAGE (no new repository, no repository delete, never public); only
  `fabrica/*`; the clean-up keeps what pons runs and would roll back to (pons's version files), and a
  deleted image is restorable for 48 hours.
- **V3, second result (2026-12-26, after #110's apply)**: with read in its own statement and
  `request.permission = 'REPOSITORY_UPDATE'` alone in the push statement, both logins list tags but
  every push is still refused, also 13 minutes after the apply. Oracle's documented narrow push policy
  grants `REPOSITORY_READ` and `REPOSITORY_UPDATE` in one statement (`any {...}`); the push statement
  now does the same. Same rights as before; not yet proved.
- **V3, third result (2026-12-26)**: still refused after #111's apply. A temporary unconditioned
  `manage repos in compartment ai:prod` (#112, about 9 minutes, reverted by #114) let the push of
  `fabrica/pons-test:proof-1` through at once. Registry-protocol pushes are evidently not matched by
  `request.permission` conditions. The push statement keeps `target.repo.name = /fabrica*/` only; under
  `fabrica/*` the publisher can then also delete a repository or make it public (owner's decision).
- **Repository auto-creation**: Oracle creates a repository on first push only if the tenancy setting
  "create repository on first push" is on, and then in the **root** compartment. It is off by default.
  terra does not manage it (a tenancy-wide setting no stack owns); the publish identity lacks
  REPOSITORY_CREATE anyway, and the proof checks both the setting and the refusal.

## R5. Clean-up: Oracle's retention policy cannot express FR-011 or live in code

- **Facts**: Oracle's retention policies are configured **in the console only** (no Terraform resource,
  no CLI command found). Criteria: images not pulled in N days, images not versioned (tagged) in N days,
  and "exempt versions" (wildcards allowed) for the first. There is **no keep-last-N**. An hourly process
  applies them; new policies are ignored for several hours. A deleted image can be restored for 48 hours.
- **Problem**: the console rule would be a hand-made change (constitution I) and cannot keep the newest 5
  (FR-011b). Spec FR-013 therefore requires the narrowest alternative, proposed before any build.
- **Decision (needs the owner's approval before PR 2)**: a scheduled workflow, `registry-cleanup.yml`
  (daily 03:30 UTC, plus manual with a dry-run switch), running `scripts/registry-cleanup.sh` with a
  **third** identity, `registry-cleanup` (API key, GitHub environment `registry-cleanup`, `main` only).
  Rights: inspect and read in `fabrica/*`, and REPOSITORY_UPDATE only for `request.operation =
  'DeleteContainerImage'`; nothing else in the registry. Oracle's own retention stays at its default
  (keep everything) and is checked, not changed. The rule (data-model.md *Clean-up rule*) is pure logic
  over the image list, tested offline with recorded listings.
- **Alternatives**: the console retention policy with exempt deploy labels and "not pulled in 90 days"
  (hand-made; loses FR-011b; a stable app's rollback target could go); doing the clean-up from fabrica's
  release job with the publishing credential (would require the publishing credential to delete,
  contradicting FR-007); no automatic clean-up (fails the spec).
- **V4 (verify)**: the operation-name condition works for `registry-cleanup` (allows delete, refuses
  push). Fallback: REPOSITORY_INSPECT + REPOSITORY_READ + REPOSITORY_UPDATE, with the same exception as V3.

## R6. Who can read each secret

- `pons-registry-fetch`: pons (production) only, by name through `pons_secret_names`; `pons-uat-dev` and
  servers (`server-*` only) are refused; `scripts/scope-proof.sh` `pons_prod_secrets` gains it.
- `registry-publish`: no pons or server identity names it. The owner (Administrators) reads it and copies
  it into fabrica's release environment. As with every prod secret, the everyday apply credential
  (`terraform-ci`, `manage secret-family in ai:prod`) can technically read it; that credential is behind
  the owner's approval and is unchanged. Recorded, not new.
- Outputs: the fetch secret's id, the registry host and the repository paths; never a token.
- **V5 (verify)**: whether the provider marks `oci_identity_auth_token.token` sensitive. Either way the
  existing log redaction (`plan-comment.sh --redact-only`) already hides `token = "…"`, and
  `scripts/tests/registry.test.sh` checks outputs and redaction.

## R7. Rotation without a code change

- **Decision**: the spec 012 pattern. Repository variables `REGISTRY_PUBLISH_TOKENS` and
  `REGISTRY_FETCH_TOKENS` (default `["1"]`) feed `TF_VAR_registry_publish_tokens` /
  `TF_VAR_registry_fetch_tokens`; the **last** label is written to the vault. Routine: `["1","2"]` →
  fabrica or pons picks up the new token and proves it → `["2"]`. Leak: straight to `["2"]`, old token
  gone in the same apply. The `registry-cleanup` API key rotates like every other API key
  (runbook `login-key-rotate`).
- Yearly reminder: `key_inventory` lists both tokens with a rotate-by date one year after creation.

## R8. Storage warning

- **Facts**: Oracle's registry metrics page could not be read (404), so no Monitoring metric for registry
  storage is confirmed. Each repository reports `billable_size_in_gbs`; buckets report `approximateSize`.
- **Decision**: the daily clean-up run sums the registry's billable size and the two media buckets'
  sizes and, at or above **16 GiB** (of 20), publishes a WARNING to the `prod-alerts` topic (the existing
  production alarm route, FR-019) naming runbook `registry-storage`, and fails the run. The identity gets
  `read buckets` for the two media buckets and `use ons-topics` limited to publishing in `ai/prod`. The
  state stores (a few MB, in compartment `terraform`) are left out and the runbook says so. 16 GiB leaves
  4 GiB, more than one release of every app at today's sizes.
- **V6 (verify)**: if Oracle Monitoring does expose a registry storage metric, a real alarm in prod is
  preferred and replaces the script check in a later PR.
- **Alternatives**: a GitHub issue only (the R2 usage precedent; not the production alarm route).

## R9. Labels, fingerprints and what the clean-up may delete

- **Facts**: `is_immutable` exists on the repository resource but Oracle documents it as "not supported
  yet". Moving a label = pushing the same manifest under that label (REPOSITORY_UPDATE).
- **Decision**: repositories are created mutable; protection comes from the contract: fabrica never
  reuses a release label, and pons runs by fingerprint (FR-005 fallback, FR-009). The four deploy labels
  are the only labels that move.
- **Multi-platform images**: an image index points at untagged child manifests; deleting "untagged
  leftovers" would break it. Decision: fabrica publishes **single-platform `linux/arm64` images with no
  attached attestations** (every server is A1). The clean-up deletes an untagged image only if it is
  older than 7 days **and** the repository holds no image index; otherwise it reports untagged images and
  deletes none. **V7 (verify)**: the listing shows the manifest media type; if not, untagged images are
  never deleted automatically, only reported.
- **V8 (verify)**: the service-gateway path: a fetch from `prod-app` succeeds with the NAT route
  temporarily irrelevant, i.e. the registry host resolves into the Oracle Services Network range the
  gateway routes. Check by resolving the host on the server and comparing with the route table's
  service CIDR. If it does not, fetches still work through NAT (free under 10 TB) and the plan notes it.

## R10. Pull requests and order

| PR | Stack | Change |
|---|---|---|
| 1 | bootstrap | `ci-identity` auth tokens; identities `registry-publish`, `registry-fetch`, `registry-cleanup`; secrets `registry-publish`, `pons-registry-fetch`; `pons_secret_names`; everyday CI `manage repos` / plan `read repos` in `ai:prod`; workflows pass the two token variables; invariant tests |
| 2 | prod (+ workflow) | `modules/registry`, `stacks/prod/registry.tf` with `fabrica/pons-test`, outputs; `registry-cleanup.yml` and `scripts/registry-cleanup.sh`; runbook entries; pons and fabrica contracts |
| 3 | none | proofs `docs/proofs/0015-app-image-registry.md`, records V1–V8 |

PR 1 must be applied before PR 2 is planned: the everyday credentials need `repos` rights first (spec 012
R5). Owner steps between: put the `registry-cleanup` private key in its GitHub environment; copy the
publishing token into fabrica. **Rollback**: PR 2 removes cleanly with `allow-destroy` while the
repository holds only the test image; PR 1 reverts by removing the identities (tokens die with them).

## Sources

- Oracle, Details for Container Registry (policy reference): https://docs.oracle.com/iaas/Content/Identity/Reference/registrypolicyreference.htm
- Oracle, Policies to Control Repository Access: https://docs.oracle.com/iaas/Content/Registry/Concepts/registrypolicyrepoaccess.htm
- Oracle, Retaining and Deleting Images Using Retention Policies: https://docs.oracle.com/en-us/iaas/Content/Registry/Tasks/registrymanagingimageretention.htm
- Oracle, Creating a Repository: https://docs.oracle.com/en-us/iaas/Content/Registry/Tasks/registrycreatingarepository.htm
- Oracle, Pushing Images Using the Docker CLI: https://docs.oracle.com/en-us/iaas/Content/Registry/Tasks/registrypushingimagesusingthedockercli.htm
- Oracle, Getting an Auth Token: https://docs.oracle.com/en-us/iaas/Content/Registry/Tasks/registrygettingauthtoken.htm
- Oracle, Deleting Images: https://docs.oracle.com/en-us/iaas/Content/Registry/Tasks/registrydeletingimages.htm
- Oracle, Container Registry Overview: https://docs.oracle.com/en-us/iaas/Content/Registry/Concepts/registryoverview.htm
- Oracle, Always Free Resources: https://docs.oracle.com/iaas/Content/FreeTier/resourceref.htm
- Oracle, Container Registry product page: https://www.oracle.com/uk/cloud-native/container-registry/
- OCI Terraform provider, `oci_artifacts_container_repository`: https://docs.oracle.com/en-us/iaas/tools/terraform-provider-oci/latest/docs/r/artifacts_container_repository.html
- OCI Terraform provider, `oci_artifacts_container_configuration`: https://docs.oracle.com/en-us/iaas/tools/terraform-provider-oci/latest/docs/r/artifacts_container_configuration.html
