# Research: Separate pons credentials for production and for test and development

Sources: this repository on 2026-12-14, pons's brief 1 (`pons/brainstorm/01-*.md`) and the
`oracle.oci.oci` inventory plugin. Items marked **verify** are confirmed on the first real run.

## R1. Names

- **Decision**: cloud identity `pons-uat-dev`, public key `bootstrap/keys/pons-uat-dev-<yyyymm>.pub.pem`;
  login key `pons-ci-uat-dev.pub` in `stacks/uat/keys` and `stacks/dev/keys`. `pons` and `pons-ci` keep
  their names.
- **Rationale**: the name says what the set reaches. Renaming `pons` would recreate the user and group
  and change production. Bootstrap matches key files with `^<identity>-[0-9]{6}…`, so
  `pons-uat-dev-202612.pub.pem` is never picked up by `pons`.
- **Alternatives**: `pons-nonprod` (vague: staging is non-prod but belongs to the production set);
  renaming to `pons-prod` (needless churn).

## R2. Rights of the two identities

- **Decision**: one local list builds the inventory statements for a given set of environments, and both
  identities use it: `read instance-family` and `read virtual-network-family` per environment, plus
  `inspect compartments in tenancy`. `pons` gets `["prod"]` and the named prod secrets;
  `pons-uat-dev` gets `["uat", "dev"]` and `pons-access-ci` in each. Full lists: data-model.md.
- **Rationale**: the inventory plugin reads instances, VNIC attachments, VNICs and subnets, and lists
  compartments, so compute and network reads are both needed. Both families are read-only and hold no
  secret: boot data carries only a secret's id (spec 004).
- **Compartment names** are visible to both identities. `inspect` gives names and ids, not contents;
  FR-004 allows it. Without it the plugin cannot walk the tree.
- **Alternatives**: single resource types (`instances`, `vnics`, `vnic-attachments`, `subnets`) instead
  of families. Narrower, but `pons` would then change in production or the two would differ, and the
  plugin has never run here. Revisit once pons's inventory works.
- **verify**: a summary of the plugin (not confirmed line by line) says it drops hosts silently when a
  compartment answers 404. So a missing right looks like an empty inventory, not an error; the contract
  tells pons to check that the expected hosts are present.

## R3. How the narrowing is applied

- **Decision**: one bootstrap apply creates the second identity and narrows the first.
- **Rationale**: pons has no workflows yet, so nothing is interrupted. Expected plan: **6 added** (user,
  group, membership, capabilities, API key, policy), **3 changed** (`pons` policy; user and group
  descriptions, which must say "production"), **0 destroyed**. Any other count stops the apply.
- **Rollback**: revert the pull request and apply; the old statements return. No data is involved.
- **Alternatives**: add first, narrow in a second apply. Protects running jobs that do not exist.

## R4. Login keys

- **Decision**: in `stacks/uat/keys` and `stacks/dev/keys`, remove `pons-ci.pub` and add
  `pons-ci-uat-dev.pub`. `stacks/prod/keys` is untouched. No Terraform code or module changes.
- **Rationale**: each stack reads `keys/*.pub`, and the server module ignores later changes to
  `metadata["ssh_authorized_keys"]`. So the plan for `dev` is empty and no dev apply is needed. A uat
  server gets the new list on its next create.
- **uat run**: `stacks/uat/` is a server-level path, so the pull request needs a uat create from its
  branch before merge. The same run is the proof for User Story 3.
- **Running dev server**: keeps `pons-ci` until pons swaps it (FR-013). Order, so nobody is locked out:
  add the new key, prove a login with it, remove `pons-ci`, prove it is refused. The owner's key is
  never touched.

## R5. Tests that need no cloud

- **Decision**:
  - `bootstrap/tests/invariants.tftest.hcl`: the statement set of each identity must **equal** an
    expected set. This replaces the two runs that expect `pons` to read uat's and dev's token. It also
    asserts that `pons-uat-dev` never names `ai:prod`, and that it has at least one API key file.
  - `scripts/tests/login-keys.test.sh`: compares key material (not file names or comments) in the three
    `keys/` folders. prod = owner + `pons-ci`; uat = dev = owner + `pons-ci-uat-dev`; the two pons keys
    differ; only single-line public keys are present; no workflow sets `ssh_public_keys`.
- **Rationale**: equality catches any widening, not just the cases someone thought of. The stack tests
  pass a mock key list, so they never see the real files; a script does, as
  `heartbeat-address.test.sh` does for outputs.
- **API key check**: without a matching file, the module quietly creates an identity that cannot
  log in, so the test must catch a misnamed file.

## R6. A proof whose refusals mean something

- **Decision**: extend `scripts/scope-proof.sh` with identity `pons-uat-dev`, rewrite the `pons` case,
  and add `denied_existing`. It runs the **same command** first with the owner's profile, which must
  succeed, then with the tested identity, which must get an authorisation error. Output is discarded.
- **Rationale**: OCI answers `NotAuthorizedOrNotFound` for both "refused" and "does not exist". Today's
  `pons` case reads `server-proof-not-granted`, a secret that does not exist, so it would pass whatever
  the rights were. Running the identical command as the owner rules out missing targets and typos.
- **One list of production secrets** in the script serves both identities, and a test compares it with
  `pons_secret_names` in bootstrap, so a secret added later cannot be left out of the proof. The shared
  list also adds `pons-access-ci` and `pons-mysql-admin` to the `uat` and `dev-operator` refusals.
- **No change right**: the script tries to set dev's display name to the name it already has. It
  changes nothing even if wrongly allowed. The script's "no case writes on purpose" note is amended. Production gets no such attempt; the equality test covers it.
- **Where it runs**: the owner's laptop, with profiles `pons`, `pons-uat-dev` and the owner's own.
  terra's workflows never hold pons's keys.
- **Script test**: `scripts/tests/scope-proof-pons.test.sh`, with a stub `oci`: passes on designed
  behaviour; fails on a leak, on a missing target and on a non-authorisation error; prints no value.

## R7. Login checks that cannot pass by accident

- **Decision**: every key test uses `-o IdentitiesOnly=yes -o IdentityAgent=none -F /dev/null -i <key>`.
- **Rationale**: otherwise SSH also offers the owner's key from the agent or config, and a login that
  should fail succeeds (or the reverse is misread).
- **Production check without pons's token**: the owner passes the login gate with their own login and
  offers only the new key; `app` and `workers` must answer `Permission denied (publickey)`. This tests
  the server itself. The gate is tested separately by offering the uat and dev tokens to `ssh-app`
  and `ssh-workers`.

## R8. Rotation instructions

- **Decision**: the root README table gets one row for each cloud key and one for login keys; the steps
  for login keys go in a new runbook entry, `login-key-rotate`, because they involve running servers.
  `bootstrap/README.md` lists the new identity and who reaches uat and dev.
- **Rationale**: README holds rotation today (constitution VII); login keys have no entry at all.
- **Key inventory**: `key_inventory` covers the new cloud key automatically once `key_consumers` has an
  entry (a missing entry fails the plan). Login keys are not bootstrap's, so the runbook lists them.

## R9. Delivery

- **Decision**: two pull requests.
  1. **bootstrap**: identity, rules, tests, proof script, documents. Apply, then run the proof.
  2. **uat and dev keys**: key files, test, runbook, pons contract. uat run from the branch, merge.
  Proof results are recorded in `docs/proofs/0011-split-pons-credentials.md`.
- **Rationale**: the uat login in PR 2 reads the uat access token with `pons-uat-dev`, so PR 1 must be
  applied first. The contract note in PR 2 describes what is then true.

## R10. The shared uat and dev set

- **Decision**: keep one set for both, and forbid push-capable git credentials on dev (FR-015).
- **Rationale**: branch code on uat could reach a running dev server. `main` has no branch protection, so
  a push credential found there would lead to the production set. Without one, the route ends at dev.
- **Alternatives**: a separate dev set (a third identity and key to keep and rotate); revisit if pushing
  from dev becomes necessary or anyone else can push.

## Verify list

| Item | Check | Fallback |
|---|---|---|
| R2 | pons's first inventory run with each identity lists the expected hosts | Add the missing read right in bootstrap, for that identity's environments only |
| R3 | Plan counts are 6 added, 3 changed, 0 destroyed | Stop and explain the difference before any apply |
| R4 | Plan for `dev` is empty on PR 2 | Stop: the ignore rule is not working as written |
