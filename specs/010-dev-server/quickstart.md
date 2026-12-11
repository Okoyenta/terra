# Quickstart: validating the dev server (spec 010)

Offline checks run on every PR; real checks are owner steps, recorded in
`docs/proofs/0010-dev-server.md`. Nothing here applies without the owner's go-ahead for that apply.

## Offline (any branch)

```bash
pre-commit run --all-files
scripts/run-tests.sh                      # includes stacks/dev, bootstrap invariants
bash scripts/tests/dev-power.test.sh      # start/stop table with a stub oci
terraform -chdir=stacks/dev init -backend=false && terraform -chdir=stacks/dev validate
```

Expected: all pass. A scratch change that sets the dev range to 10.10.0.0/16, gives the server a
public IP, sets `state`, adds a second server or routes `code` to `people-and-ci` makes a test fail.

## Real runs, in PR order

1. **PR 1 bootstrap applied** (owner go-ahead): `scope-proof.yml` for `dev-operator` shows power
   and suppression actions allowed only in `ai/dev` (they report "not found" until dev exists) and
   everything else refused. **Verify** R3(a): the alarm-suppression grant is accepted by IAM.
2. **PR 2 global applied**: global plan clean; `drift.yml` for global clean.
3. **PR 3 dev planned** on the PR: about 30 resources to add, 0 to change or destroy; no NAT limit
   error expected.
4. **Dev apply** (owner go-ahead; `apply.yml`, root `dev`, counts from the PR): the instance is
   created, the tunnel turns healthy, the job stops the server. Check:
   - instance `dev-dev` is `STOPPED`; `dev-dev-down` has a standing suppression; no email on
     `dev-alerts`;
   - a fresh plan of dev is empty (R1 verify, stopped).
5. **Start button** (`dev.yml`, `start`): the run ends `RUNNING` and lists both hostnames.
   - Open `https://code.appliedintelligent.com`: Cloudflare login, then the interface (or a 502
     until pons installs it, which still proves the route); without login: Access page.
   - `ssh ssh-dev.appliedintelligent.com` through `cloudflared access`: works after login.
   - A plan of dev is empty (R1 verify, running); `drift.yml` reports nothing for dev.
6. **Isolation** (on the dev server, over `ssh-dev`), each must fail within 5 s:
   ```bash
   for ip in <app ip> <workers ip>; do nc -z -w5 "$ip" 22; done
   nc -z -w5 10.10.2.20 3306
   for net in 10.10.1 10.10.2; do for h in $(seq 1 254); do for p in 22 3306 5432; do nc -z -w1 "$net.$h" "$p" && echo "OPEN $net.$h:$p"; done; done; done
   ```
   Expected: no `OPEN` line. Reading a prod and a uat `server-*` secret by id with the instance
   principal returns `NotAuthorizedOrNotFound`. Outbound `curl https://example.com` works (dev's own
   NAT).
7. **pons**: a pons CI job reads `pons-access-ci` in `ai/dev` and reaches `ssh-dev` with `dev-ci`;
   the same token on `code.appliedintelligent.com` is refused.
8. **Stop button**: run ends `STOPPED`; no `dev-dev-down` email in the next 15 minutes.
9. **Real failure while running**: start dev, then stop it from the server (`sudo poweroff`), not
   the button. Within about 10 minutes `dev-dev-down` emails `dev-alerts`. Press stop afterwards to
   restore the standing suppression.
10. **Nightly stop**: leave dev running past 22:00 UTC; the scheduled run stops it; the next night's
    run reports "dev already stopped".
11. **Month end**: the invoice shows no dev charge (SC-007).

Each step's result, date and run link go in `docs/proofs/0010-dev-server.md`.
