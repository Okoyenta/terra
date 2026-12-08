# Runbook

Every alarm names its entry here (constitution X). Each entry: what fired, severity, what to do.

## state-store-growth

- **Alarm**: `<bucket>-storage` (`terraform-state`, `terraform-state-bootstrap`,
  `terraform-state-uat`), severity **WARNING**, topic `bootstrap-alerts`.
- **Means**: a state store holds more than 1 GiB. State is a few KB per stack, so growth means
  something unexpected was written (or many versions accumulated).
- **Do**:
  1. List objects and versions: `oci os object list -bn <bucket> --all` and
     `oci os object list-object-versions -bn <bucket> --all`.
  2. Anything that is not `*.tfstate` or `*.lock` is unexpected: find who wrote it in OCI Audit
     (event `PutObject`, filter on the bucket) and treat an unknown writer as a key exposure
     (see `key-exposure`).
  3. If old versions are the cause, delete versions older than 90 days by hand after checking the
     current version is valid; record it in the PR that changes nothing else.

## lock-stuck

- **Means**: a plan or apply fails with `Error acquiring the state lock` and no run is active.
- **Do**:
  1. Confirm in GitHub Actions and on your laptop that no run for that root is in progress.
  2. Read the lock holder and id from the error message.
  3. `terraform -chdir=<root> force-unlock <lock-id>` with the root's credential.
  4. Never use `-lock=false` (constitution VI).

## state-restore

- **Means**: a state object was overwritten or deleted by mistake.
- **Do**:
  1. `oci os object list-object-versions -bn <bucket> --prefix <key>` and pick the last good
     version (by time and size).
  2. `oci os object get -bn <bucket> --name <key> --version-id <id> --file restored.tfstate`
     to a temporary place, then `oci os object copy` / `put` it back as the current version.
     Restoring a whole object version is not a hand edit of state.
  3. Run `plan` for the root; it must show no unexpected changes. Delete the local copy.

## vault-deletion

- **Means**: a vault (or a secret) was scheduled for deletion. OCI waits at least 7 days.
- **Do**: `oci kms management vault cancel-deletion --vault-id <id>` (or
  `oci vault secret cancel-secret-deletion --secret-id <id>`), then find the change that
  scheduled it and revert it through a PR.

## key-exposure

- **Severity**: **CRITICAL**. A key or token may have been seen by someone else (pushed in a
  commit, printed in a log, laptop lost).
- **Do, in this order** (constitution VII: rotate first, before anything else):
  1. Rotate the key using the table in the root `README.md` ("Rotating keys").
  2. Check OCI Audit (and Cloudflare's audit log for tokens) for use of the old key since the
     suspected exposure.
  3. If it was pushed in a commit, the rotation is the fix; history rewriting is optional and
     does not replace rotation.
  4. Record what happened, when, and what was rotated in a short incident note in the PR.

## budget-any-spend

- **Alert**: budget `tenancy-monthly`, rule `any-spend` (actual spend reached 1 USD this month),
  severity **WARNING**. Emailed to the owner's alert address; budget alerts need no subscription.
- **Means**: something in the tenancy is costing money. terra expects 0 USD (constitution II).
- **Do**:
  1. OCI Console, Billing & Cost Management, Cost Analysis: group by service and resource for the
     current month and find the line item.
  2. If it is explained by a deliberate change, check that the change's spec and PR stated the
     cost. If not, treat it as drift: find who created it (OCI Audit) and remove it or bring it into
     code by PR.
  3. The first time this alert ever arrives, add the date to
     `docs/proofs/0002-global-adoption/budget.md` (spec 002 SC-005: proves the email is delivered).

## budget-half

- **Alert**: rule `half` (actual spend reached 50 % of 20 USD, i.e. 10 USD), severity **WARNING**.
- **Do**: as `budget-any-spend`. At this point stop anything optional that is costing money
  until it is explained.

## budget-exceeded

- **Alert**: rule `exceeded` (actual spend reached 20 USD), severity **CRITICAL**.
- **Do**: as `budget-any-spend`, now. Stop or remove the cost source the same day; the first
  resource to outgrow a free tier must be a recorded ADR, never a surprise (constitution II).

## budget-forecast

- **Alert**: rule `forecast` (forecast spend for the month reaches 20 USD), severity **WARNING**.
- **Means**: at the current rate the month ends at or above the budget. Early in a month a small
  spend can project high; any spend at all is unexpected, so this is still worth checking.
- **Do**: as `budget-any-spend`, before the actual alerts fire.

## drift

- **Alert**: an open GitHub issue labelled `drift`, opened or commented on by the weekly
  `drift.yml` run, which also fails. Severity **CRITICAL**: drift is an incident (constitution I).
- **Means**: a plan of the named stack is not empty, or a zone or DNS record exists in Cloudflare
  without being in code, or the plan itself errored (for example an expired credential).
  A security group rule added or changed by hand shows as a plan error naming the group ("has
  rules that are not in code"): Terraform cannot see such rules as resources, so the network
  module compares each group's live rules with code. The check covers `global` and `prod`. A
  tunnel CNAME at a hostname prod owns is not drift for global (`unmanaged-dns`). Bastion sessions are never drift: they are opened by hand
  and are not in code.
- **Do**:
  1. Read the newest comment on the issue: root, run link, counts or the error.
  2. Find who changed what: OCI Audit for OCI resources, Cloudflare's audit log for zones, records
     and settings.
  3. Either set the value back by hand to what the code says, or bring the change into code by a
     PR (an `import` block for something new). Never edit state.
  4. Start `drift.yml` by hand; it must pass.
  5. Close the issue with a comment saying what changed, who changed it and how it was fixed.
- **Also**: GitHub turns off scheduled workflows after 60 days without repository activity. A
  week with no `drift` run is itself an incident: re-enable the workflow under Actions.

## unmanaged-dns

- **Means**: a global plan fails with an unmanaged zone or record error: Cloudflare holds a zone
  or record the code does not know about. Every read-only plan of `global` fails until it is
  resolved (spec 002 FR-010).
- **Do**: decide whether the item should exist. If yes, adopt it by PR: add it to its domain's
  `domain_<name>.tf` exactly as it is, with an `import` block, and get a zero-change plan. If not,
  delete it by hand and rerun the plan. If it must stay outside code, record an exception (reason
  and end trigger) and list it in the domain's `unmanaged_record_exceptions`.
- **Note**: names listed in a domain's `records_owned_elsewhere` are routed by another stack (prod's
  tunnel hostnames, spec 004). A CNAME to `<uuid>.cfargotunnel.com` there is expected and never
  fails the guard; any other record at those names still does, and is handled as above.

## registrar-change

- **Means**: a domain's registration setting (auto-renew, transfer lock, privacy) needs to change,
  or a global plan fails because it differs from code.
- **Do**: registration settings are verified in every plan but cannot be written by Terraform
  (spec 002 exception E1). Change the setting in the Cloudflare dashboard (Domain Registration),
  update that domain's `registration` in code in the same PR, and check that the PR's plan is
  clean. If the plan failed because someone changed it by hand, decide which value is right and
  make code and dashboard agree; record it on the drift issue.

## allow-destroy

- **Alert**: the `plan` check on a pull request fails at "allow-destroy guard (prod)". Severity
  **WARNING**: nothing has changed yet, but merging would destroy or replace something in prod.
- **Means**: the prod plan has a resource that "will be destroyed" or "must be replaced"
  (constitution VI). The failure lists the addresses.
- **Do**:
  1. Read why. A replacement often comes from a change to an attribute that forces a new resource
     (a subnet range, a VCN range); prefer a new resource plus a migration over replacing
     something that holds data.
  2. If the destroy or replacement is intended, write in the PR description why, and the rollback
     path. Replacing or deleting data-bearing resources (database, bucket, subnet range) needs the
     owner's explicit agreement first.
  3. Only then add the `allow-destroy` label; the plan re-runs and passes with a warning.
  4. Apply as usual through `apply.yml`, typing the reviewed counts.

## bastion-break-glass

- **When**: Cloudflare Tunnel or Access is down and a prod server must be reached. This is the only
  break-glass path (constitution III). Severity of the situation: **CRITICAL**.
- **Do**:
  1. Find your public address (`curl -s https://checkip.amazonaws.com`).
  2. Open a PR that sets `bastion_client_cidrs = ["<your address>/32"]` in `stacks/prod/main.tf`.
     Do not use a wider range; the plan refuses anything wider than /24 and never allows
     `0.0.0.0/0`. Merge after `checks`, then start `apply.yml` with root `prod` and the counts
     (expect 0 to add, 1 to change, 0 to destroy). GitHub and OCI do not depend on Cloudflare.
  3. Open a **port-forwarding** session (it needs no agent plugin on the server), at most 3 hours:
     `oci bastion session create-port-forwarding --bastion-id <prod bastion_id output>
     --target-private-ip <server private IP> --target-port 22 --ssh-public-key-file <your key>.pub
     --session-ttl 10800`, then run the SSH command the session shows.
  4. Do the work. Changes to the server itself belong to pons; record anything done by hand.
  5. Delete the session if it is still open (`oci bastion session delete`); it ends on its own
     after its TTL anyway.
  6. Revert the allow-list to `["192.0.2.1/32"]` by PR and apply it the same day.
  7. Record the incident: why the bastion was needed, who opened which session, and when the
     allow-list was closed again.
- **Note**: if the session connects to the bastion but not to the server, the empty default
  security list may be blocking the bastion's outbound traffic (spec 003 research R5, task T048).
  The fallback is an outbound-only security list on the bastion's subnet (TCP 22 to the network's
  range), added by PR.
