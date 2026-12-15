# Quickstart: validating spec 014

Results go in `docs/proofs/0014-auth-addresses.md`. Applies run only in CI, with the owner's approval.

## Before merge (no cloud credentials)

```bash
pre-commit run --all-files
scripts/run-tests.sh          # uptime-monitor, prod and global tests pass
```

- **PR 1 (global)**: the plan has no resource changes.
- **PR 2 (prod)**: the plan matches `contracts/global-and-prod.md`, "Expected prod plan". It has:
  - 4 to add (2 records, 1 Access application, 1 monitor);
  - 1 in place (the `app` tunnel's configuration);
  - 0 destroyed or replaced;
  - no change to the apex or staging monitors.

## After the applies (owner)

| # | Check | Expected | Spec |
|---|---|---|---|
| P1 | List the zone before PR 2 and after it, then diff | Exactly `auth` and `auth-admin` added, both CNAMEs to the `app` tunnel | SC-003, US5 |
| P2 | `curl -sI https://auth.appliedintelligent.com/` ten times | An answer from Caddy every time (no Cloudflare 502/1033), and no Access redirect | SC-001, US1 |
| P3 | `curl -sI http://auth.appliedintelligent.com/` | Redirected to HTTPS | US1 |
| P4 | Open `https://auth-admin.appliedintelligent.com` in a private window | The Access login appears. The owner gets through to Caddy. Another email is refused. | SC-002, US2 |
| P5 | `curl` `auth-admin` with the `prod-ci` service token headers | 403 from Access | US2 |
| P6 | Better Stack: the `auth` monitor | Paused, keyword `"UP"`, URL `…/health/ready`, name `CRITICAL sign-in-down …`. The other two are unchanged and paused. | US3, US4 |
| P7 | Wait a day with the monitor paused while the page fails | No email | SC-004 |
| P8 | Next weekly drift run | Empty for global and prod | US4, US5 |

## After pons brief 6 serves Keycloak (owner)

| # | Check | Expected | Spec |
|---|---|---|---|
| P9 | Open `https://auth.appliedintelligent.com/health/ready` | `"UP"` shown | contract C3, C4 |
| P10 | Merge and apply PR 3 (switch-on) | The plan changes exactly one monitor, in place | SC-006 |
| P11 | Stop Keycloak, or cut its database connection, while the server stays up | Email within 10 minutes; it resolves after a restart (research V1) | SC-005, US3 |
| P12 | `https://auth.appliedintelligent.com/admin/` | Refused (pons C5) | Edge case |
