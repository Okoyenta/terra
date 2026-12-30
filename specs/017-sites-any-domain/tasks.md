---

description: "Task list for sites on any domain: one wildcard route per domain, and a registry repository for site images"
---

# Tasks: Sites on Any Domain — one wildcard route per domain, and a registry repository for site images

**Input**: Design documents from `specs/017-sites-any-domain/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (FR-017). Each phase's test tasks come first and must fail
before their implementation exists. Terraform tests are plan only, with mocks; scripts have Bash tests.

**Organization**: grouped by user story, in delivery order. Stories 1–3 are all P1; story 3 comes first because
the wildcard must be accepted by global before prod creates it.

- **PR 1, bootstrap**: Phases 1–2. The list, its module, the everyday token's zones. No resource changes.
- **PR 2, global**: Phase 3 (US3). Adoption from the list, acceptance of the wildcard. No resource changes.
- **PR 3, prod**: Phases 4–7 (US2, US1, US4, docs). The wildcard route and `fabrica/sites`.

**Agent rule**: tasks marked **(owner)** are the owner's: approvals, applies, GitHub secrets and checks on live
systems. Agents run plans, tests and checks. They never apply, and never read `*.tfvars`, state, keys or secret
contents (CLAUDE.md). Commits and pull requests wait for the owner's word.

**Running tests**: while working, run only the affected roots, in parallel. Run all of `scripts/run-tests.sh` at
each checkpoint.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: the user story (US1–US4) the task serves

---

## Phase 1: Setup

- [X] T001 Create branch `017-sites-any-domain-1-bootstrap` from `main`, carrying `specs/017-sites-any-domain/`.

---

## Phase 2: Foundational — the list, its module and the everyday token (PR 1)

**Purpose**: one validated entry per domain, readable by every root that needs it (FR-001, FR-008, FR-009;
research R1, R2).

### Tests

- [X] T002 [P] Write `modules/site-domains/tests/site-domains.tftest.hcl` (no providers). Runs:
  1. One entry with only `zone_id`: `domains` has the defaults of `data-model.md` Domain entry.apex, Domain entry.retired and Domain entry.records; `wildcards` has the domain with `apex = false`; `accepted_names` is `*.<domain>` alone.
  2. `apex = true`: `accepted_names` also holds the domain itself.
  3. `retired = true`: absent from `wildcards`, still in `zone_ids`, `domains` and `accepted_names`.
  4. Two entries: `zone_ids` is sorted and holds both.
  5. `expect_failures`: an empty list; an upper-case or malformed domain key; a missing or malformed `data-model.md` Domain entry.zone_id; two entries with one zone id; an unknown attribute (`zoneid`); an unknown attribute in `data-model.md` Domain entry.registration; a record without `id` (`data-model.md` Domain entry.records); a non-boolean `apex` or `retired`; `apex = true` with an A, AAAA or CNAME record at the domain itself.
- [X] T003 [P] Extend `scripts/tests/changed-roots.test.sh`: add a stub `bootstrap/` root and `stacks/domains.yaml`; a change to that file alone selects exactly the roots whose code reads it, and a comment naming it does not count. Keep the existing products cases.
- [X] T004 [P] Write `scripts/tests/domains-list.test.sh`: fails when `stacks/domains.yaml` repeats a top-level key (`data-model.md` Domain entry, key), and proves the check with a repeated-key sample in a temporary file.
- [X] T005 In `bootstrap/tests/invariants.tftest.hcl`, remove the `everyday_zone_ids` variable and add runs using a fixture `bootstrap/tests/fixtures/domains-two.yaml` (one active, one retired domain): the everyday token's zone policy names exactly those two zones; the set of tokens is unchanged (FR-020).

### Implementation

- [X] T006 Create `modules/site-domains/` (`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`; no resources or providers) in the style of `modules/products`: input `domains` (type `any`) validating `data-model.md` Domain entry.zone_id, Domain entry.apex, Domain entry.retired, Domain entry.records and Domain entry.registration, with every error naming the entry; outputs `domains`, `zone_ids`, `wildcards`, `accepted_names` as in `data-model.md` "Derived values". T002 passes.
- [X] T007 Generate `modules/site-domains/README.md` with `terraform-docs markdown table --output-file README.md modules/site-domains`.
- [X] T008 [P] Create `stacks/domains.yaml` as in contracts/stacks.md. The header states: the attributes, the apply order (bootstrap, global, prod), the retire rule, that `appliedintelligent.com`'s apex is an exact route in `stacks/prod/servers.tf`, and the constitution X exception with its reason and end trigger (FR-013). T004 passes.
- [X] T009 [P] In `scripts/changed-roots.sh`, extend the shared-list rule to `stacks/domains.yaml`, treating each list separately, so a root is selected only by a list its code reads. T003 passes.
- [X] T010 In `bootstrap/`: add `domains_file` to `variables.tf` (default `"../stacks/domains.yaml"`, must end in `.yaml`) and remove `everyday_zone_ids`; call `module "site_domains"` and use its `zone_ids` for the everyday token's zones in `cloudflare.tf`; remove the entry from `terraform.tfvars.example`; regenerate `README.md`. T005 passes.
- [X] T011 [P] Remove `TF_VAR_everyday_zone_ids` from `.github/workflows/plan.yml` and `.github/workflows/apply.yml`, and rewrite its paragraph in `docs/github-settings.md` to point to the list. Correct the mention in `stacks/global/README.md`. Leave `docs/proofs/0002-global-adoption/README.md` alone: it is a record.

**Checkpoint**: `scripts/run-tests.sh`, every `scripts/tests/*.test.sh` and `pre-commit run --all-files` pass.

- [X] T012 Open PR 1 "Take the everyday Cloudflare token's zones from one domains list (no spend)" for `bootstrap/`, and read its plan: **no resource changes** (V1). A change to the `everyday` token stops the work: the list and the secret differ.
- [ ] T013 **(owner)** Merge PR 1, apply bootstrap if the plan asks for it, then delete the secret `TF_VAR_EVERYDAY_ZONE_IDS` from the environments listed in `docs/github-settings.md`.

---

## Phase 3: User Story 3 — Adding a domain is one reviewed entry (Priority: P1) — PR 2

**Goal**: global adopts every domain from its entry and accepts its wildcard as prod's (FR-001, FR-006, FR-007,
FR-010, FR-019; research R4–R6).

**Independent Test**: with a fixture holding a made-up second domain, global's mocked plan adds only that domain's
objects; with the real list, global's plan is empty.

### Tests for User Story 3

- [X] T014 [US3] In `stacks/global/tests/global.tftest.hcl`, with a new fixture `stacks/global/tests/fixtures/domains-two.yaml` (the second domain has `apex: true` and one record), add runs:
  1. Real list: `*.appliedintelligent.com` is accepted as prod's; every record, setting and accepted name from before is unchanged.
  2. Fixture: `module.dns` has both zones, the second with always HTTPS on, TLS 1.2 and its one record; its wildcard and apex are accepted as prod's.
  3. Fixture: a domain with no `registration` is a registration exception (`data-model.md` Domain entry.registration).
  4. The import maps hold the second domain's zone, 2 settings and 1 record.
- [X] T015 [P] [US3] In `modules/dns/tests/` add runs proving the unchanged guard: a live `CNAME *.<zone>` to a tunnel passes when listed in `records_owned_elsewhere`; one to any other target fails; an unlisted wildcard fails.
- [X] T016 [P] [US3] In `modules/products/tests/products.tftest.hcl`, add `rejects_site_prefix` (`site-blog`) and a run showing `sites` and `siteblog` are accepted.

### Implementation for User Story 3

- [X] T017 [US3] In `stacks/global/variables.tf` add `domains_file` (default `"../domains.yaml"`). In `stacks/global/domains.tf` call `module "site_domains"` and build `local.domains` from it, merged with the detail in `domain_appliedintelligent_com.tf`; take that file's `zone_id` from the list; fix the settings at always HTTPS and TLS 1.2; derive `registration_exceptions` from entries without `registration`; add `accepted_names` to `zone_owned_elsewhere` as prod's. Update `imports.tf` only if the shape requires it. No resource address may change. T014 and T015 pass.
- [X] T018 [P] [US3] In `modules/products/variables.tf`, refuse names starting with `site-` and say why in the message; update its README and the naming rule in `stacks/products.yaml`'s header. T016 passes.
- [X] T019 [US3] Regenerate `stacks/global/README.md`.

**Checkpoint**: all suites pass.

- [X] T020 [US3] Open PR 2 "Adopt domains from the shared list and accept prod's wildcard (no spend)" for `stacks/global/`, and read the plans: global and prod show **no resource changes**.
- [X] T021 [US3] **(owner)** Merge PR 2 before PR 3's apply. Merged as #120 on the owner's word; its plan was empty, so there was nothing to apply.

---

## Phase 4: User Story 2 — Every existing address behaves exactly as before (Priority: P1) — PR 3

**Goal**: exact names always win, proved in tests and by comparing live answers (FR-004, FR-005, FR-014;
research R7, R9).

**Independent Test**: the ingress order test passes with a wildcard present, and tunnels without wildcards plan
exactly as before.

- [X] T022 [US2] Create branch `017-sites-any-domain-3-prod` from `main` after PR 2, for `stacks/prod/`.

### Tests for User Story 2

- [X] T023 [US2] In `modules/tunnel/tests/tunnel.tftest.hcl` add runs:
  1. Default `wildcards`: ingress, records and outputs equal today's.
  2. Two domains, one with `apex`: ingress is exactly exact routes, apexes, wildcards, `http_status:404` (`data-model.md` "Ingress order"), with `auth` and `ssh-<role>` among the exact routes.
  3. Wildcards create no Access application, and `public_hostnames` does not contain them.
  4. `expect_failures`: a service that is not on localhost; a malformed zone id or domain.
- [X] T024 [P] [US2] Write `scripts/tests/address-baseline.test.sh` with a stub `curl`: sorted output, redirect host without path or query, a line for a name that does not answer, and a non-zero exit on empty input.

### Implementation for User Story 2

- [X] T025 [US2] In `modules/tunnel/` add input `wildcards` and output `wildcard_hostnames` per `data-model.md` "Tunnel wildcard", with separate proxied CNAME resources for wildcards and apexes carrying the tag marker, and the ingress order above. Comment why `*` must not go in `routes` (it sorts first). Regenerate the README. T023 passes.
- [X] T026 [P] [US2] Write `scripts/address-baseline.sh` per research R9: names on standard input, parallel requests with a time limit, output `name status redirect-host`. T024 passes.

**Checkpoint**: the tunnel, uat (in global), dev and prod suites pass with no wildcard wired yet.

---

## Phase 5: User Story 1 — Any unused subdomain reaches the web proxy (Priority: P1) — PR 3 🎯 MVP

**Goal**: `*.appliedintelligent.com` reaches Caddy on `app` (FR-002, FR-003, FR-009, FR-013).

**Independent Test**: 10 random unused names answer from Caddy over HTTPS (quickstart step 6).

### Tests for User Story 1

- [X] T027 [US1] In `stacks/prod/tests/prod.tftest.hcl`, with a fixture `stacks/prod/tests/fixtures/domains-two.yaml`, add runs:
  1. Real list: `app`'s tunnel has the wildcard to `http://localhost:80`; `workers` has none; the outside monitors are the same as before.
  2. Fixture with a second domain and `apex: true`: only its wildcard and apex are added, with the zone id from the entry.
  3. A retired domain has no route.
  4. `expect_failures`: `apex: true` on `appliedintelligent.com`, whose apex is already an exact route (`data-model.md` Domain entry.apex).

### Implementation for User Story 1

- [X] T028 [US1] Create `stacks/prod/site-domains.tf`: `domains_file` in `variables.tf`, `module "site_domains"`, and in `outputs.tf` the output `site_domains` with the apex clash precondition. In `main.tf` pass `wildcards` to `module.tunnel` for the server `local.product_server` only, with service `http://localhost:80`. T027 passes.
- [X] T029 [US1] Regenerate `stacks/prod/README.md`.

**Checkpoint**: the prod suite passes.

---

## Phase 6: User Story 4 — Site images have one private home (Priority: P2) — PR 3

**Goal**: `fabrica/sites` exists, works with the existing logins and is never cleaned until pons can say what is in
use (FR-011, FR-012; research R8).

**Independent Test**: an image is pushed and fetched by digest with the existing logins, and a clean-up dry run
keeps it.

### Tests for User Story 4

- [X] T030 [P] [US4] In `scripts/tests/registry-cleanup.test.sh`, add a case: 7 labelled and 1 unlabelled `fabrica/sites` images, all 60 days old, none named by pons, are all kept as "held", while another repository's rules are unchanged.
- [X] T031 [US4] In `stacks/prod/tests/prod.tftest.hcl`, extend `registry_one_private_repository` (rename it) to expect `fabrica/pons-test` and `fabrica/sites`, both private. Check `scripts/tests/registry.test.sh` still holds.

### Implementation for User Story 4

- [X] T032 [P] [US4] In `scripts/registry-cleanup.sh`, add the held list `["fabrica/sites"]` as the first keep rule, and describe it and its end condition in the header. T030 passes.
- [X] T033 [US4] In `stacks/prod/registry.tf`, add `sites` to `apps` with a one-line description. T031 passes.

**Checkpoint**: `scripts/run-tests.sh`, every `scripts/tests/*.test.sh` and `pre-commit run --all-files` pass.

---

## Phase 7: Polish, delivery and proofs (PR 3)

- [X] T034 [P] In `docs/runbook.md` add `domain-add` and `domain-retire` per contracts/stacks.md, including that global plans fail between adding a zone and merging its entry; add the listed domains to `unmanaged-dns` and the hold to the registry entries (FR-015).
- [X] T035 [P] Write `docs/pons/hosted-sites.md` and `docs/fabrica/hosted-sites.md` from contracts/handover.md, and add the hold to `docs/pons/image-registry.md` and `docs/fabrica/image-registry.md` (FR-016).
- [X] T036 [P] Create `docs/proofs/0017-sites-any-domain.md` with one empty row per step of quickstart.md, and the list of existing names to compare (from global's accepted names, the products and the zone's records).
- [X] T037 [P] Update `CLAUDE.md`, item 12 in `terra Infrastructure Repository Build Guide.md`, and `brainstorm/18-brainstorm-sites-on-any-domain.md` (static sites moved to a later spec; research R3).
- [ ] T038 Open PR 3 "Route every unused subdomain to app and add the site image repository (no spend)" for `stacks/prod/`. The prod plan adds 1 record and 1 repository and changes `app`'s tunnel configuration in place; global and dev show no changes. Anything else stops the work.
- [ ] T039 Open a draft PR from a scratch branch that adds only a made-up second domain to `stacks/domains.yaml`: bootstrap, global and prod are selected. Record the plans in `docs/proofs/0017-sites-any-domain.md` (global is expected to fail on the import), then close it unmerged (SC-004).
- [ ] T040 **(owner)** Save the `scripts/address-baseline.sh` output and the MX and TXT records, then merge PR 3 and apply prod (quickstart step 4).
- [ ] T041 Run quickstart steps 5–8 and record them in `docs/proofs/0017-sites-any-domain.md`: an empty `diff`, 10 of 10 random names, unchanged mail records, an empty global plan (SC-001, SC-002). If an existing address changed, propose reverting PR 3 at once.
- [ ] T042 **(owner)** Push a test image to `fabrica/sites`, fetch it by digest on `app`, dry-run `registry-cleanup.yml`, and record it in `docs/proofs/0017-sites-any-domain.md` (quickstart steps 9–10, SC-005, SC-006).
- [ ] T043 **(owner)** Confirm the bill is 0 USD and the monitor count is unchanged; record it in `docs/proofs/0017-sites-any-domain.md` (SC-007).
- [ ] T044 Tick the finished tasks here in `specs/017-sites-any-domain/tasks.md` and tell pons brief 9 it can start its programs on `app` (SC-003 is proved by its first site).

---

## Dependencies & Execution Order

- **Phase 2** blocks everything. **PR 1 → PR 2 → PR 3**, each applied before the next one's apply.
- **US3 (Phase 3)** needs Phase 2. Its prod half (routes for a second domain) is proved in T027.
- **US2 (Phase 4)** needs only the tunnel module; it can be written while PR 2 is in review.
- **US1 (Phase 5)** needs US2's module change (T025) and US3 applied (T021).
- **US4 (Phase 6)** is independent of the routes and could ship alone after Phase 1.
- Within a phase: tests first and failing, then implementation, then README.

### Parallel opportunities

- **Phase 2**: T002, T003, T004 together; then T008, T009, T011 beside T006.
- **US3**: T015 and T016 beside T014; T018 beside T017.
- **US2**: T024 beside T023; T026 beside T025.
- **US1**: none; both files depend on each other.
- **US4**: T030 and T032 beside T031 and T033.
- **Phase 7**: T034, T035, T036, T037 together.

## Implementation Strategy

**MVP**: Phases 1–5. US1 is what pons needs, but it must not ship without US2's route order, nor before US3's
acceptance is applied. US4 rides in the same prod PR and can be dropped to its own PR if it holds things up.

**Stop points**: T012 (token unchanged), T020 (global empty), T038 (exact counts), T041 (nothing else changed).

**Rollback**: revert PR 3. Its plan destroys the wildcard record and the repository, so it needs `allow-destroy`;
remove the images first if any exist.
