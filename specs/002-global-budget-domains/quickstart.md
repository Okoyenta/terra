# Quickstart: validating the global stack

Each step lists who runs it, what to run, and the expected result. Applies run only through
`apply.yml` on `main`, started by the owner (constitution VI). Agents may plan but never apply.

## 0. Prerequisites

- Spec 001 is applied (state stores, CI identities, everyday and identity environments).
- The bootstrap credential change is merged and applied (see contracts/ci-workflows.md): the
  `global-plan` read-only token is in `everyday-plan` and `everyday-apply`, and every zone id is in
  `TF_VAR_EVERYDAY_ZONE_IDS`.
- The `drift` label exists in the repository.

## 1. Checks and tests (no credentials)

```bash
pre-commit run --all-files
scripts/run-tests.sh            # now also runs stacks/global/tests
```

Expected: everything passes. The tests prove the four budget alerts and the amount, that zones
have `prevent_destroy`, that an unmanaged record or zone fails the plan, and that a registrar
mismatch fails the plan.

## 2. Inventory (owner, read-only token)

```bash
CLOUDFLARE_API_TOKEN=<global-plan token> scripts/cloudflare-inventory.sh <account_id> \
  > docs/proofs/0002-global-adoption/inventory.json
```

Expected: one entry per zone with records, the two settings and registration. Note the
`expected_imports` count in `docs/proofs/0002-global-adoption/README.md`.

## 3. Budget PR (US1)

Open a PR that adds `modules/budget` and the `stacks/global` budget call.

- Posted plan: `0 to import, 5 to add, 0 to change, 0 to destroy` (budget + 4 alert rules), or
  imports instead if the inventory found an existing budget.
- After the owner's apply (budget alerts need no subscription; the read-back is the proof). Read it back with
  `oci budgets budget list --compartment-id <tenancy>` and `oci budgets alert-rule list
  --budget-id <id>`: 20 USD, four rules and the recipient as data-model.md. A fresh plan shows no
  changes. Receipt of the first real alert email is added to the proof when it arrives.

## 4. Adoption PR (US2)

Open a PR that adds `modules/dns`, `modules/domains`, the per-domain locals and `imports.tf`.

- Posted plan: `<expected_imports> to import, 0 to add, 0 to change, 0 to destroy`. Any other
  count means the code is fixed, never Cloudflare.
- After the apply: a fresh plan shows **No changes** (save it to `docs/proofs/0002-global-adoption/`).
  `dig` every inventoried record and compare it with the inventory. Load every site, and send and
  receive a test email per domain with MX records. Record the results.

## 5. Drift check (US4)

- Start `drift.yml` by hand on a clean stack: it succeeds and no issue appears.
- Change one adopted record's TTL in the dashboard and start it again: the run fails and an
  issue `Drift detected` (label `drift`) holds the plan.
- Start it again: the same issue gets a new comment, and there is still one open issue.
- Add a throwaway TXT record by hand and start it again: it fails, and the comment names
  `TXT <name> <content>` as unmanaged.
- Revert both hand changes and start it again: it succeeds. Close the issue with the cause.
  Record everything in `docs/proofs/0002-global-adoption/drift.md`.

## 6. Secure-transport PR (US3)

Open a PR that changes only `settings` to `always_use_https = "on"` and `min_tls_version = "1.2"`
on every domain.

- Posted plan: `0 to import, 0 to add, <2 × zones or fewer> to change, 0 to destroy`, and only
  `cloudflare_zone_setting` addresses.
- Before the apply, on one host (control): a TLS 1.1 handshake succeeds, proving the client can
  still offer 1.1, so a later refusal is the server's:

```bash
openssl s_client -connect <host>:443 -servername <host> -tls1_1 -cipher 'DEFAULT@SECLEVEL=0' </dev/null 2>&1 | grep -E '^ *Protocol|alert'
```

- After the apply, per site:

```bash
curl -sI http://<host>/ | head -1        # 301/308 to https
# -tls1 and -tls1_1 end in a handshake alert; -tls1_2 shows "Protocol  : TLSv1.2"
for v in -tls1 -tls1_1 -tls1_2; do
  openssl s_client -connect <host>:443 -servername <host> $v -cipher 'DEFAULT@SECLEVEL=0' </dev/null 2>&1 | grep -E '^ *Protocol|alert'
done
```

  Then send and receive a test email per domain with email. Record the results in
  `docs/proofs/0002-global-secure-transport.md`. If anything breaks, revert this PR alone and
  apply.
