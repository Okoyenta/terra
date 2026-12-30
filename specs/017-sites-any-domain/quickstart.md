# Quickstart: proving Sites on Any Domain

Results go in `docs/proofs/0017-sites-any-domain.md`. Applies run in CI with the owner's approval.

## Before any apply

1. `pre-commit run --all-files` and `scripts/run-tests.sh`: pass without cloud credentials.
2. Plans match the table in [contracts/stacks.md](./contracts/stacks.md). In particular, bootstrap leaves
   `everyday` unchanged (V1).
3. Trial draft PR with a made-up second domain: only `stacks/domains.yaml` changes and all three roots are
   selected. The global plan cannot import a made-up zone, so the mocked tests prove the added resources
   (SC-004). Close the PR unmerged.

## Around PR 3 (prod)

4. Before the apply, save the output of `scripts/address-baseline.sh` for every existing name.
5. After it, run it again: `diff` is empty (SC-002).
6. Open 10 random unused names over HTTPS: a valid certificate and Caddy's answer each time (SC-001). One over
   HTTP redirects to HTTPS.
7. Compare the MX and TXT records with the list from before: unchanged.
8. Run the global plan: no change (the wildcard is accepted).

## Images

9. Push a small arm64 image to `fabrica/sites` with the publishing login; fetch it by digest on `app` (SC-005).
10. Dry-run the clean-up: every `fabrica/sites` image is kept as "held". The Bash test covers more than 5 images
    older than 30 days (SC-006).

## Finally

11. The bill is 0 USD and the monitor count is unchanged.
