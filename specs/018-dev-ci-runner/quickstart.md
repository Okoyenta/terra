# Quickstart: checking the contract

No cloud access is needed. The walls themselves are proved by pons, with the checks in dev's contract.

1. **pons brief 10** (SC-001): go through its "What" and "Open questions" in
   `../pons/brainstorm/10-brainstorm-dev-ci-runner.md`. Each is answered by the documents or left to pons there.
2. **Credentials** (SC-002): look up each row of [data-model.md](data-model.md#credential) in
   `docs/pons/credentials.md`. Same answer, and exactly two allowed.
3. **Jobs** (SC-003): sort lint, unit tests, an image build, the release bot and a test that needs a secret with
   `docs/fabrica/ci-runner.md` alone. The first two may use dev; the others may not.
4. **Walls** (SC-004): each of W1 to W7 in `docs/pons/dev-role.md` has a check and an expected result.
5. **Nothing rented** (SC-005): `git status --short` lists Markdown files only.
6. **Repository checks**: `pre-commit run --all-files` and `scripts/run-tests.sh` pass.
7. **Links**: every relative link and heading link in the three documents resolves.
