# Quickstart: validating the uat environment (spec 005)

Owner steps marked **(owner)** change real infrastructure and need the owner's go-ahead for that
step. Results go in `docs/proofs/0005-uat-environment.md`.

## Prerequisites

1. **(owner)** NAT gateway limit raised to 3 in eu-frankfurt-1: Console → Governance &
   Administration → Limits, Quotas and Usage → Networking → NAT Gateway Count → "Request a
   service limit update". Confirm the limit reads 3.
2. Bootstrap PR (research R14 step 1) merged and applied through the identity pipeline;
   `scope-proof.yml` run, uat cases pass.
3. Global PR (step 2) merged and applied; the owner confirmed the `uat-alerts` subscription email.
4. GitHub environment `uat`: deployment branches "All branches", no reviewer, holds only the
   `terraform-uat` secrets. GitHub notifications for failed workflows on.

## Offline checks (every PR)

```bash
pre-commit run --all-files
scripts/run-tests.sh            # includes stacks/uat, stacks/global, modules/tunnel, bootstrap
bash scripts/tests/uat-age.test.sh
bash scripts/tests/capacity-retry.test.sh
```

Expected: all pass. On a scratch branch each of these makes a test fail: uat cidr 10.10.0.0/16, a
`cloudflare` provider in `stacks/uat`, `assign_public_ip = true`, a second `servers` entry, the
reaper limit changed to 30 h.

## Real runs (uat PR branch)

| # | Step | Expected |
|---|---|---|
| 1 | **(owner)** Actions → uat → Run workflow, branch = the PR branch, action `create` | Run finishes with no approval click; summary lists ssh hostname, private IP, tags, `access_secret_id`, branch, commit, reaper deadline; commit status `uat-tested` green |
| 2 | **(owner)** `ssh` to `ssh-uat.appliedintelligent.com` through `cloudflared access` after email login | Shell on `uat-uat` |
| 3 | CI SSH with the `uat-ci` token (pons or a test job) | Reaches the server; without token: refused by Access |
| 4 | **(owner)** pons runs its playbook against uat | Playbook passes (link recorded) |
| 5 | On the uat server: `curl --max-time 5` to prod `app`/`workers` private IPs and 10.10.2.x | No route / timeout |
| 6 | On the uat server: read `server-app-tunnel-token` from `prod-vault` with instance principal | Refused (closes spec 004's deferred proof) |
| 7 | With `terraform-uat`: list prod instances; read `terraform-state` | Refused (scope proof) |
| 8 | Run `create` again from another branch | Refused, names the existing uat; nothing changes |
| 9 | Read boot data (`metadata.user_data`) of `uat-uat` | No token |
| 10 | **(owner)** Run `destroy` | `ai/uat` holds no VCN or instance; uat state empty; no alarm email; tunnel shows inactive |
| 11 | **(owner)** Run `create`, leave it | First reaper run after 3 h destroys it; summary shows `expired` |
| 12 | Next invoice | uat lines under 1 cent per run (4-core, 24 GB allowance) or about 0.07 USD (strict) |

## Server-level check

Open a draft PR that touches `modules/server/` without a uat run: status `uat-tested` is red,
"needs uat create on <sha7>". Run step 1 on that branch: it turns green.
