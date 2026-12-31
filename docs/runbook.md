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
  fails the guard; any other record at those names still does, and is handled as above. The same holds for
  `*.<domain>` of every domain in `stacks/domains.yaml` (spec 017). A new zone is adopted by its entry there
  ([domain-add](#domain-add)).

## registrar-change

- **Means**: a domain's registration setting (auto-renew, transfer lock, privacy) needs to change,
  or a global plan fails because it differs from code.
- **Do**: registration settings are verified in every plan but cannot be written by Terraform
  (spec 002 exception E1). Change the setting in the Cloudflare dashboard (Domain Registration),
  update that domain's `registration` in code in the same PR, and check that the PR's plan is
  clean. If the plan failed because someone changed it by hand, decide which value is right and
  make code and dashboard agree; record it on the drift issue.

## allow-destroy

- **Alert**: the `plan` check on a pull request fails at "allow-destroy guard". Severity
  **WARNING**: nothing has changed yet, but merging would destroy or replace something in prod, or
  a backup store or Pages project in global.
- **Means**: the prod plan has a resource that "will be destroyed" or "must be replaced"
  (constitution VI), or the global plan does so to an R2 backup store (its bucket, lifecycle or
  lock), a Pages project or a Pages custom domain (spec 008 research R10, spec 016 research R6), for
  example when a product is removed from `stacks/products.yaml`. Other global changes, such as records, are not
  guarded. The failure lists the addresses.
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
- **Note**: the bastion reaches servers through `<env>-sl-bastion` (TCP 22 out to the network's
  range only). If a session connects to the bastion but not to the server, check that list first
  (spec 003 research R5, T048).

## server-down

- **Alert**: OCI alarm `prod-<role>-down` (the server sent no CPU metric for 5 minutes), severity
  **CRITICAL**, to the `prod-alerts` topic. It repeats every 2 hours until it clears.
- **Means**: the instance is stopped, hung, or its Oracle Cloud Agent stopped reporting. Sites and
  SSH on that server are probably unreachable.
- **Do**:
  1. OCI Console, Compute, Instances (compartment `ai/prod`): read the instance state. Look only;
     do not change settings in the console (they would be drift).
  2. If OCI stopped it (maintenance, or reclaiming an idle free instance), start it from the console
     and record the date and reason here or in the incident note. If it is running, the agent is the
     likely cause: reach the server and run `systemctl status oracle-cloud-agent`.
  3. Reach the server through its tunnel (`ssh-<role>`), or through `bastion-break-glass` if the
     tunnel is down too.
  4. If the instance is gone or broken beyond repair, recreate it by PR (a `replace` plan needs the
     `allow-destroy` label); pons then rebuilds the software.
- **uat**: `uat-uat-down` alarms come from a throwaway uat server and arrive on the low-priority
  `uat-alerts` topic (spec 005 FR-013). Check whether a uat run is going (the `uat` workflow); if
  none is, ignore it, the reaper will remove any leftover. Never act on prod for a uat alarm.
- **dev**: `dev-dev-down` arrives on the low-priority `dev-alerts` topic (spec 010 FR-015). A stop
  by the `dev` workflow suppresses the alarm first, so this email means dev
  stopped or hung **without** the button: an OS crash, `poweroff` on the server, OCI maintenance, or
  a start whose server never reported. Read the instance state (compartment `ai/dev`); if it is
  stopped and you do not need it, press **stop** in the `dev` workflow to restore the suppression
  (it changes nothing else). If it is running and hung, reach it through `ssh-dev` or bastion.
  Never act on prod for a dev alarm.

## server-cpu

- **Alert**: OCI alarm `prod-<role>-cpu` (CPU above 80 % for 15 minutes), severity **WARNING**.
- **Means**: the server is short of CPU; pages and jobs may be slow.
- **Do**: find the process (Grafana on the workers server, or `top` over SSH). If the load is
  expected and lasting, resize through the `servers` list in `stacks/prod/servers.tf` by PR: a
  resize reboots the server, and the plan refuses totals over the free limits (`free_ocpus`).
  Otherwise fix the cause in pons or fabrica.
- **uat**: `uat-uat-cpu` alarms come from a throwaway uat server and arrive on the low-priority
  `uat-alerts` topic (spec 005 FR-013). Check whether a uat run is going (the `uat` workflow); if
  none is, ignore it, the reaper will remove any leftover. Never act on prod for a uat alarm.
- **dev**: `dev-dev-cpu` arrives on the low-priority `dev-alerts` topic while dev runs: usually a
  coding agent working hard, or a CI job of fabrica once pons's runner is there (spec 018). Check it over
  `ssh-dev`; cancel a runaway CI job in fabrica's Actions, and stop dev only if that does not help. Never
  act on prod.

## server-memory

- **Alert**: OCI alarm `prod-<role>-memory` (memory above 90 % for 15 minutes), severity
  **WARNING**.
- **Means**: the server is close to running out of memory; the kernel may start killing processes.
- **Do**: as `server-cpu`, with `free -m` and `ps aux --sort=-rss | head` over SSH, and
  `free_memory_gb` as the limit.
- **uat**: `uat-uat-memory` alarms come from a throwaway uat server and arrive on the low-priority
  `uat-alerts` topic (spec 005 FR-013). Check whether a uat run is going (the `uat` workflow); if
  none is, ignore it, the reaper will remove any leftover. Never act on prod for a uat alarm.
- **dev**: `dev-dev-memory` arrives on the low-priority `dev-alerts` topic while dev runs: usually a
  coding agent or its tools using too much memory, or a CI job of fabrica (spec 018). Check it over
  `ssh-dev`; cancel a runaway CI job in fabrica's Actions, and stop dev only if that does not help. If CI
  jobs cause it often, pons lowers the runner's ceiling or the job moves to GitHub's runners. Never act on
  prod.

## tunnel-down

- **Alert**: Cloudflare notification `[CRITICAL] prod-<role> tunnel down`, emailed to the owner.
- **Means**: the server's `cloudflared` lost its connection to Cloudflare: the sites and SSH
  through Access on that server are down. A tunnel that never connected after it was created is
  "inactive" and sends no alert; the post-apply check catches that case.
- **Do**:
  1. Check `server-down` first: a stopped server also stops its tunnel.
  2. Reach the server through `bastion-break-glass` (the tunnel cannot be used) and run
     `systemctl status cloudflared` and `journalctl -u cloudflared --since -1h`.
  3. If `/etc/cloudflared/tunnel.env` is missing (first boot), read `/var/log/cloud-init-output.log`
     for the vault read: the server reads `server-<role>-tunnel-token` with its instance identity,
     so check the vault secret exists and the server's dynamic group and policy (bootstrap).
  4. If the token was rotated, follow `tunnel-token-rotate` step 3.
  5. Never put the token in boot data, a file in the repo or a chat: it is a credential.

## tunnel-token-rotate

- **When**: a tunnel token may have leaked, or on the owner's rotation schedule.
- **Do** (no code change; research R5):
  1. Start `apply.yml` with root `prod`, `replace = module.tunnel["<role>"].random_bytes.secret`
     and the counts from its plan (the secret, the tunnel and the vault secret are replaced or
     updated; the instance is not). Approve it in the `infra-prod` environment.
  2. The vault secret `server-<role>-tunnel-token` now holds the new token; the old tunnel is gone,
     so the server is disconnected until step 3 (`tunnel-down` fires).
  3. On the server (bastion, since the tunnel is down), re-run the vault read of the first-boot
     script (`/var/lib/cloud/instance/scripts/part-001` writes `/etc/cloudflared/tunnel.env`), then
     `systemctl restart cloudflared`. pons may automate this step later.
  4. Check the tunnel shows healthy in the Cloudflare dashboard and the hostnames answer.
- **uat** (spec 005): the uat token `server-uat-tunnel-token` lives in `uat-vault` and is written by
  global. Rotate it with `apply.yml` root `global`,
  `replace = module.uat_tunnel.random_bytes.secret`, between uat runs. The next uat server reads the
  new token at first boot, so no step 3 is needed.

## login-key-rotate

- **When**: yearly, or at once after a suspected exposure (then [key-exposure](#key-exposure) applies).
- **The keys** (spec 011): `pons-ci` opens the production servers; `pons-ci-uat-dev` opens uat and dev.
  Rotating one never involves the other. The private halves are in pons's GitHub environments:
  `staging`, `prod` and `shared` for the first, `uat` and `dev` for the second.
- **Know first**: terra gives a server its login keys only when it is created. Changing a file here does
  nothing to a running server; pons changes those.
- **Do**:
  1. On the laptop, outside the repository: `ssh-keygen -t ed25519 -C <name> -f ~/.ssh/<name>-new`
     (no passphrase: pons uses it unattended).
  2. PR replacing the public half, keeping the file name: `stacks/prod/keys/pons-ci.pub`, or
     `pons-ci-uat-dev.pub` in **both** `stacks/uat/keys/` and `stacks/dev/keys/` (a uat run is needed
     before merge, see [uat-test](#uat-test)). Plans for prod and dev stay empty.
  3. On each running server the key opens (`app` and `workers`, or `dev-dev` started first), through
     pons: add the new key, log in with it, remove the old one. Never remove the owner's key. uat needs
     nothing: the next one is created with the new key.
  4. Replace the private half in the environments above, then delete the laptop copies.
- **Check**: the new key logs in and the old one gets `Permission denied (publickey)`. Use
  `ssh -F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -i <key>` with the
  `cloudflared access ssh` proxy command; without those options SSH may offer the owner's key and hide
  the refusal.
- **If pons cannot log in**: the owner's key still works through Access; failing that,
  [bastion-break-glass](#bastion-break-glass).

## access-token-rotate

- **Alert**: Cloudflare notification `[WARNING] prod-ci Access token expiring`, emailed to the
  owner before the CI service token's one-year lifetime ends.
- **Means**: when the token expires, CI (pons) can no longer SSH to the servers through Access.
- **Do** (no code change):
  1. Start `apply.yml` with root `prod`,
     `replace = module.access.cloudflare_zero_trust_access_service_token.ci` and the counts from its
     plan. Approve it in `infra-prod`.
  2. The vault secret `pons-access-ci` gets a new version with the new client id and secret; pons
     reads the latest version on its next run. Nothing else changes.
  3. Run a pons job that SSHs to a server to prove the new token works.
- **uat** (spec 005): the `uat-ci` token is written to `pons-access-ci` in `uat-vault` by global, and
  its expiry alert names `uat-ci`. Rotate it with `apply.yml` root `global`,
  `replace = module.uat_access.cloudflare_zero_trust_access_service_token.ci`, and prove it on the
  next uat run.

## site-down

- **Alert**: Better Stack monitor `CRITICAL site-down <hostname> ...`, emailed to the Better Stack
  team. The monitors of `appliedintelligent.com` and `staging.appliedintelligent.com` start
  **paused**: nothing serves the sites until pons does.
- **Switch-on**: each address has its own switch (spec 014). Once an address serves, a one-line PR in
  `stacks/prod` adds it to `site_monitors_enabled`, e.g. `{ "appliedintelligent.com" = true }`. Its
  plan changes that monitor only, in place. A key that is not a monitored address fails the plan.
- **Means**: the site did not answer `https://<hostname>/` with a success status.
- **Do**:
  1. Open the site. A Cloudflare error page (502, 1033) means the origin or the tunnel: check
     `tunnel-down` and `server-down` for the `app` server. A page from the server itself (500, 503)
     means the web server or the app: check Caddy and the app containers (pons, fabrica).
  2. Check Cloudflare's status page for an incident on their side.
- A product's production API has its own entry, [api-down](#api-down).

## sign-in-down

- **Alert**: Better Stack monitor `CRITICAL sign-in-down auth.appliedintelligent.com ...`, emailed to
  the Better Stack team (spec 014). Every product signs in at `auth`, so this is an outage of all of
  them.
- **Means**: `https://auth.appliedintelligent.com/health/ready` did not contain `"UP"`: Keycloak is
  not ready (often its database), Keycloak is down, Caddy does not publish the page, or the server or
  tunnel is down.
- **Do**:
  1. Open `https://auth.appliedintelligent.com/health/ready`.
     - A Cloudflare 502 or 1033: check `tunnel-down` and `server-down` for the `app` server.
     - A 503 with `"DOWN"`: Keycloak runs but is not ready. Check which check is down; for the
       database, check its alarms (`mysql-unreachable` or the PostgreSQL ones in pons) and
       Keycloak's logs (pons).
     - A 502 from Caddy: Keycloak's container is down (pons).
     - A 404: Caddy no longer publishes the page; the pons contract `docs/pons/auth-addresses.md`
       C3 is broken (pons).
  2. Try a real sign-in to one product to confirm the impact.
- **Switch-on**: the monitor starts **paused**. Only once the page shows `"UP"` through the public
  address, a one-line PR sets `site_monitors_enabled = { "auth.appliedintelligent.com" = true }`
  (keep any other keys already there).
- **If Keycloak changes the page** (path or text) in an upgrade, change the `auth` route's `monitor`
  in `stacks/prod/servers.tf` in the same release; until then this alert fires.

## api-down

- **Alert**: Better Stack monitor `CRITICAL api-down <p>-api.appliedintelligent.com ...`, emailed to
  the Better Stack team (spec 016). The product's production API is unhealthy: the product is down for
  every user. Only the production API is monitored; its staging API and web apps are not (constitution
  X exception, spec 016 research R9).
- **Means**: `https://<p>-api.appliedintelligent.com/health` (or the entry's `api_health.path`) did
  not answer a success containing `"status":"ok"` (or its `api_health.keyword`).
- **Do**:
  1. Open the health page.
     - A Cloudflare 502 or 1033: check `tunnel-down` and `server-down` for the `app` server.
     - A 502 from Caddy: the product's production containers are down (pons).
     - A 404: Caddy does not route the name or publish the page (pons contract
       `docs/pons/product-addresses.md` P1, P2).
     - A 503 or a body without the text: the API runs but cannot serve, often its database (fabrica,
       pons; `mysql-unreachable` for MySQL).
  2. Open the staging API (`<p>-api-staging`) for comparison: if it is down too, suspect the server or
     shared pieces.
- **Switch-on**: the monitor starts **paused**. Once the page shows the text through the public
  address, a one-line PR adds `"<p>-api.appliedintelligent.com" = true` to `site_monitors_enabled` in
  `stacks/prod/variables.tf` (keep the other keys). Its plan changes that monitor only, in place.
- **If the API changes its page** (path or text), change the product's `api_health` in
  `stacks/products.yaml` in the same release; until then this alert fires.

## product-add

- **Add a product**: one entry in `stacks/products.yaml`, `<p>: {}` (spec 016). Name: 2–30 lower-case
  letters, digits and single hyphens, starting with a letter, not ending in `-api` or `-staging`, not
  starting with `site-`, and none of its four names already in the zone (both plans check). The PR plans global and prod:
  - global: 6 to add (projects `<p>` and `<p>-staging`, their domains, their CNAMEs);
  - prod: 3 to add (the `<p>-api` and `<p>-api-staging` records, the paused `<p>-api` monitor) and the
    `app` tunnel's configuration in place.
  Nothing else may change. Apply global, then prod.
- **Monitor budget**: Better Stack's free plan has 10 monitors. In use: apex, staging, auth (3), 3
  reserved for the company site and blogs (`betterstack_monitors_elsewhere`), 1 per product. With
  `lumen` that is 7: room for 3 more products. Prod's plan fails past 10; a further product needs a
  paid plan (an ADR, constitution II) or a smaller reserve.
- **Then**: fabrica deploys the web app to the two projects (`docs/fabrica/product-addresses.md`) and
  pons routes the two API names (`docs/pons/product-addresses.md`); switch on the monitor as in
  [api-down](#api-down) once `/health` passes.
- **Remove a product**: take its traffic off first. Removing the entry destroys its projects (and
  every deployment in them), domains, records, routes and monitor, so the plan is blocked unless the
  PR carries the `allow-destroy` label and states why ([allow-destroy](#allow-destroy)).
- **Rename**: not in place. Add the new name, move fabrica and pons to it, then remove the old one.

## domain-add

- **Add a domain**: one entry in `stacks/domains.yaml` (spec 017); its header lists the attributes. Every
  unused subdomain then reaches Caddy on `app`, and the domain itself with `apex: true`. Cost 0 USD.
- **Do**, in order:
  1. Prepare the pull request first. From the moment the zone exists at Cloudflare, every global plan and
     drift run fails until its entry is merged ([unmanaged-dns](#unmanaged-dns)).
  2. Add the domain at Cloudflare (free plan) and copy its zone id into the entry. If Cloudflare imported
     records, list them with `scripts/cloudflare-inventory.sh`; put each in the entry with its id, or delete
     it by hand. `apex: true` needs the domain itself free of A, AAAA and CNAME records.
  3. Read the three plans: bootstrap changes the `everyday` token in place; global imports the zone, its two
     settings and its records; prod adds 1 record, or 2 with the apex, and changes `app`'s tunnel
     configuration in place. Nothing may be destroyed or replaced anywhere. If
     the `everyday` token would be **replaced**, its value changes: copy the new one to GitHub
     (`docs/github-settings.md`) before the global apply.
  4. Merge, then apply **bootstrap, global, prod**, in that order.
  5. Change the name servers at the registrar if Cloudflare asks. Once the domain shows as active, open an
     unused name on it: Caddy's not-found page, with a valid certificate.

## domain-retire

- **Retire a domain**: move its sites first. Set `retired: true` on its entry: prod removes its wildcard and
  apex, the zone and its records stay. The prod plan destroys those records, so the PR needs the
  `allow-destroy` label and states why ([allow-destroy](#allow-destroy)).
- **Remove it completely**: only after that apply. Deleting the entry while the zone exists fails the plan,
  because a zone cannot be destroyed from code. Delete the zone at Cloudflare by hand (its records and mail go
  with it), then remove the entry in a pull request and apply global and bootstrap.
- **Roll back**: remove `retired: true` and apply prod.

## monitoring-silent

- **Alert**: Better Stack heartbeat `CRITICAL monitoring-silent prod alertmanager ...`, emailed to
  the Better Stack team (spec 009). It starts **paused**: nothing sends signals until pons installs
  Alertmanager. PR 3 of spec 009 sets `monitoring_heartbeat_enabled = true` in `stacks/prod`.
- **Means**: Alertmanager on `workers` sent no signal for 5 minutes (one is expected every minute).
  Every other prod alert from the monitoring stack may be silent too: treat it as "prod is
  unwatched" until it resolves.
- **Do**:
  1. Is `workers` up? Check `server-down` for `workers` and the OCI console. If it is down, follow
     `server-down`; the heartbeat resolves on its own when Alertmanager is back.
  2. Is Alertmanager running? Over SSH through Access (or `bastion-break-glass`), check its
     container (pons).
  3. Can `workers` reach Better Stack? `curl -sS -o /dev/null -w '%{http_code}' https://uptime.betterstack.com/`
     from `workers` (outbound goes through the NAT gateway).
  4. Is Alertmanager sending to the current address? Compare (by hash, never printing it) the
     address in its configuration with the vault secret `pons-betterstack-heartbeat`. After a
     rotation pons must re-read the secret.
- **Switch on** (once): only after the heartbeat shows recent signals in Better Stack, or pons
  confirms Alertmanager's calls get HTTP 200. Merge the PR that sets
  `monitoring_heartbeat_enabled = true` (plan: 1 to change), and watch 10 minutes. If it alerts at
  once, signals are not arriving: revert the PR and fix the sender first.
- **Maintenance** longer than 5 minutes (Alertmanager or `workers` restart): accept the alert, or
  pause the heartbeat in Better Stack for the window. The next plan and the weekly `drift.yml` show
  the hand pause as drift; the next prod apply resumes it.
- **Rotate** (the address leaked, or the heartbeat was deleted by hand): start `apply.yml` with root
  `prod`, `replace = module.monitoring_heartbeat.betteruptime_heartbeat.this` and the counts from
  its plan (the heartbeat replaced, the vault secret updated in place). Approve it in `infra-prod`.
  That plan prints the **old** address, which the apply retires (spec 009 research R2). Then pons
  re-reads `pons-betterstack-heartbeat` and reloads Alertmanager.

## backup-silent

- **Alert**: Better Stack heartbeat `<SEVERITY> backup-silent <job> managed_by=terra env=prod
  stack=prod role=backup`, emailed to the Better Stack team (spec 013). All six start **paused**;
  each is switched on by its own key in `backup_heartbeats_enabled` (`stacks/prod/variables.tf`).
- **Means**: the named job sent no success signal for its period plus grace. A job signals only after
  a successful run, so a run that failed looks the same as a run that never started.

  | Check (key) | Severity | Expected | Alert after | pons job | Writes to |
  |---|---|---|---|---|---|
  | `prod mysql backup` (`mysql_prod`) | CRITICAL | nightly | 30 h | prod main database dump | `ai-backups-prod` |
  | `staging mysql backup` (`mysql_staging`) | WARNING | nightly | 30 h | staging main database dump | `ai-backups-staging` |
  | `prod postgres backup` (`postgres_prod`) | CRITICAL | nightly | 30 h | prod AI database dump | `ai-backups-prod` |
  | `staging postgres backup` (`postgres_staging`) | WARNING | nightly | 30 h | staging AI database dump | `ai-backups-staging` |
  | `settings export` (`settings_export`) | WARNING | weekly | 8 days | settings export | pons's choice |
  | `restore drill` (`restore_drill`) | WARNING | monthly | 33 days | restore drill | (restores, writes nothing) |

  A CRITICAL one means production data has no fresh copy: fix it the same day. Oracle keeps no
  backup of the free MySQL; these dumps are the only ones.
- **Do**:
  1. Is `workers` up? Check `server-down` for `workers`. If it is down, follow `server-down`; then
     run the job by hand once it is back (`monitoring-silent` will also have fired).
  2. Did the job run and fail? Read its log on `workers` (pons). Fix it there; a failed run sends no
     signal by design.
  3. Did a backup reach R2 anyway (`backup-restore` step 1)? Then the job worked and only its signal
     failed: check 4 and 5.
  4. Can `workers` reach Better Stack? `curl -sS -o /dev/null -w '%{http_code}' https://uptime.betterstack.com/`
     from `workers`.
  5. Is the job using the current address? Compare (by hash, never printing it) the address in the
     job's configuration with its vault secret (`backup_heartbeat_secret_ids` gives the ids; names
     `pons-betterstack-backup-*`, `pons-betterstack-settings-export`, `pons-betterstack-restore-drill`).
     After a rotation pons must re-read it.

  Once fixed, run the job by hand: its signal resolves the alert.
- **Switch on** (once per job): only after that check shows a recorded signal in Better Stack, or pons
  confirms the job's call got HTTP 200. Merge a PR that adds the key with `true` to
  `backup_heartbeats_enabled`'s default (plan: 1 to change). A misspelt key fails the plan. If the
  check alerts after one period plus grace, the job is not signalling: switch it off and fix it first.
- **Maintenance** (a job paused on purpose for longer than its grace): pause that check in Better
  Stack for the window, or switch it off by PR. A hand pause shows as drift in the next plan and the
  weekly `drift.yml`; the next prod apply resumes it.
- **Rotate** (an address leaked, or a check was deleted by hand): start `apply.yml` with root `prod`,
  `replace = module.backup_heartbeat["<key>"].betteruptime_heartbeat.this` and the counts from its
  plan (the heartbeat replaced, its vault secret updated in place). That plan prints the **old**
  address, which the apply retires (spec 009 research R2). Then pons re-reads the secret. The other
  five checks are untouched. A leaked address lets anyone fake a successful backup: rotate first.

## alert-mail-volume

- **Alarm**: `prod-alert-mail-volume`, severity **WARNING**, topic `prod-alerts` (spec 012 FR-014).
- **Means**: 80 or more alert emails were sent within 24 hours. 3,000 a month are free; beyond that
  Oracle charges per email (about 0.085 USD per 1,000). Either one fault is raising many alerts, or
  someone else is using the sending credential.
- **Do**:
  1. Open your inbox. Do the emails explain the number? If so, fix the fault behind them, and ask for
     better grouping or longer repeat times in Alertmanager (pons).
  2. If you did not receive that many, treat the credential as leaked: rotate it at once (constitution
     VII), by the [steps for a leak](#alert-mail-rotate).
  3. To see the count by hand: OCI Console, Monitoring, Metrics Explorer, compartment `ai/prod`,
     namespace `oci_emaildelivery`, metric `EmailsAccepted`, interval 1 day, statistic Sum.
- It clears by itself once fewer than 80 emails fall within the last 24 hours.

## alert-mail-undelivered

- **Alarms**: `prod-alert-mail-hard-bounced`, `-soft-bounced`, `-suppressed`, `-blocked` and
  `-complaint`, severity **CRITICAL**, topic `prod-alerts` (spec 012 FR-013).
- **Means**: an alert email did not reach you. After a hard bounce or a spam complaint Oracle puts the
  address on its suppression list and silently drops **every** later alert to it. Treat alert mail as
  down until a test alert arrives; watch the dashboards meanwhile.
- **Never mark an alert as spam.** That is a complaint, and it stops all alert mail. If alerts land in
  spam, mark them as *not* spam.
- **Do**:
  1. Is your mailbox working and not full? Send yourself a message from another account.
  2. Is the address blocked? With your own administrator profile:
     `oci email suppression list --compartment-id <tenancy OCID> --all`.
  3. If it is listed and the mailbox works, lift the block:
     `oci email suppression delete --suppression-id <id>`. Do this only for your own address.
  4. For `-blocked` or repeated `-soft-bounced`: check that the records of
     `alerts.appliedintelligent.com` still resolve (SPF, DKIM, DMARC), and look at Oracle's status page.
  5. Send a test alert and wait for it to arrive.
- **By hand**: Metrics Explorer as above, with `EmailsHardBounced`, `EmailsSoftBounced`,
  `EmailsSuppressed`, `EmailsBlocklist` and `EmailComplaints`. `EmailsRelayed` counts mail the other
  side accepted; it says nothing about spam folders.

## alert-mail-missing

- **When**: alerts by mail have stopped, or a test alert did not arrive, and no alarm says why. No
  alarm can see a message that was accepted and then filed as spam.
- **Do**:
  1. Look in the spam folder. If it is there, mark it as **not** spam (marking it as spam stops all
     alert mail, see [alert-mail-undelivered](#alert-mail-undelivered)).
  2. Run `scripts/alert-mail-proof.sh` (its header says what it needs). It sends three messages from
     the `app` server with the credential pons uses.
     - **Accepted and they arrive**: the mail service works; the fault is in Alertmanager (pons).
     - **Accepted, but they do not arrive**: follow [alert-mail-undelivered](#alert-mail-undelivered).
     - **`error: login refused`**: the credential in the vault is not valid. Check the last bootstrap
       apply and the variable `ALERT_MAIL_CREDENTIALS`.
     - **The approved sender is refused**: check that the sender still exists and that the `alert-mail`
       policy names it: `oci email sender list -c <ai/prod OCID>`.
  3. Open a message that did arrive and look at its original: SPF, DKIM and DMARC must all pass. If one
     fails, plan `global`: its records may have been changed by hand.

## alert-mail-rotate

- **When**: yearly (`terraform output key_inventory` shows the date), or at once after a suspected leak.
- **The input** is the GitHub repository variable `ALERT_MAIL_CREDENTIALS` (Settings, Secrets and
  variables, Actions, Variables): a JSON list of one or two labels. Unset means `["1"]`. The **last**
  label is the one pons gets. It holds no secret.
- **How to apply**: start `apply.yml` with root `bootstrap` and `reviewed_plan` =
  `0 to import, 0 to add, 0 to change, 0 to destroy`. It refuses and shows the real plan in its job
  summary. Check it against the counts below, then start it again with those counts.
- **Routine**:
  1. Set the variable to the current label and a new one, for example `["1","2"]`. Apply. Expected:
     1 to add, 1 to change (the secret), 0 to destroy.
  2. pons reads the secret again. Send a test alert and wait for it to arrive, then run
     `scripts/alert-mail-proof.sh`.
  3. Set the variable to the new label alone, `["2"]`. Apply. Expected: 0 to add, 0 to change, 1 to
     destroy.
  4. `SECRET_STAGE=PREVIOUS scripts/alert-mail-proof.sh`: the old credential is refused.
- **After a leak**:
  1. Set the variable to a new label alone. Apply. Expected: 1 to add, 1 to change, 1 to destroy.
     **Alert mail stops here** until step 2; watch the dashboards.
  2. pons reads the secret again; send a test alert.
  3. Run routine step 4. Look at `EmailsAccepted` for mail you did not send
     ([alert-mail-volume](#alert-mail-volume)).
- Any other count: stop and read the plan. Never reuse a label.
- **Never delete the variable once it has been set.** Unset means `["1"]`, so the next bootstrap apply
  would replace the live credential. A bootstrap plan that touches the credential outside a rotation
  means the variable is wrong: correct it before applying.

## capacity-retry

- **When**: a prod `apply.yml` run hit `Out of host capacity`: OCI had no free Arm capacity in
  that availability domain. Not an alert; you see it in the run you started.
- **What the job did** (`scripts/capacity-retry.sh`, spec 004 research R7): up to 3 attempts, 10
  minutes apart. After a capacity error it re-planned with `availability_domain_offset` 1, then 2
  (the next availability domains), and applied the new plan only if it stayed inside your
  reviewed counts: 0 to import, no more adds or changes, and no destroy or replace except an
  instance that the failed launch left tainted. A server made in another domain stays there
  (`ignore_changes` on `availability_domain`).
- **Reading the log**: each attempt is a collapsed group `apply, attempt N`. A refusal prints the
  reason, the capacity error, the reviewed counts and the re-plan's counts.
- **When it gives up**:
  1. Nothing half-made is lost: what was created is in state, and a failed instance is tainted, so
     the next plan replaces it.
  2. Try again later (capacity comes and goes, often within hours): start `apply.yml` again with the
     counts of a fresh plan, which may differ from the PR's because part of the change exists now.
     Read that plan before typing its counts.
  3. Keep the reviewed PR as it is. Do not shrink or reshape the `servers` list to dodge capacity:
     that changes what was reviewed for a transient problem.
  4. If it refused a re-plan, read why: anything other than capacity is a real problem to fix by PR.
- **uat**: `uat.yml create` uses the same retry, inside the counts of its own plan. If it gives up,
  run `destroy` (or let the reaper do it) and press create again later.

## mysql-storage

- **Alarm**: `prod-mysql-storage`, severity **WARNING**, topic `prod-alerts` (spec 006 FR-017).
- **Means**: the main database uses more than 70% (35 GB) of its 50 GB. The free system's storage
  is fixed and **cannot grow**; at 100% every write fails and every app stops.
- **Do**:
  1. Find what grew: through pons, list schema sizes (`information_schema.tables`, grouped by
     schema) for prod and staging. Do not log in by hand: the admin password is never handled by a
     person.
  2. Clean up where safe (old logs, sessions, expired rows), through the owning app or pons.
  3. If real data needs the room, write an ADR to move to a paid shape (constitution II, XI) and a
     brief that states its monthly cost. Storage can grow only on a paid shape, or by restoring a
     backup into a bigger paid system.
- **If it is a false alarm**: the metric name is verified at the first apply (spec 006 research R9);
  if the alarm never reports data, check its query in the console against the metrics the
  `oci_mysql_database` namespace lists.

## mysql-admin-rotate

- **Means**: the MySQL admin password (`pons-mysql-admin` in `prod-vault`) must change: yearly,
  after a suspected exposure (do this first, constitution VII), or when pons asks.
- **Status**: **unavailable until pons ships its rotation playbook** (a linked pons change). Until
  then, a suspected exposure is handled by restricting access (the database is reachable only from
  `app` and `workers`) and asking the pons owner to ship the playbook.
- **Do** (no code change; no person reads either value):
  1. Start `apply.yml` with root `prod`, `replace = module.mysql.random_password.admin` and the
     counts from its plan (1 to add and 1 to destroy for the password, 1 to change for the secret).
     The vault secret gets a new CURRENT version; the old one becomes PREVIOUS. The database is
     untouched: Terraform ignores its admin password (spec 006 research R7).
  2. Run pons's rotation playbook. It logs in with the PREVIOUS version and runs
     `ALTER USER dbadmin` with the CURRENT one.
  3. Prove it: run any pons job that logs in as admin. Until step 2 runs, pons's admin login fails;
     application users are not affected.
- **Never**: change `admin_password` in Terraform, remove it from `ignore_changes`, or set the
  password in the console. The provider cannot update it in place, so Terraform would rebuild the
  database.

## mysql-maintenance

- **Means**: Oracle upgrades the main database (version and configuration) on its own schedule,
  inside the weekly 2-hour window that starts **`sun 05:00` UTC**: 06:00 Sunday in Lagos (no
  daylight saving), Saturday 00:00–01:00 Eastern and 21:00–22:00 Pacific in the US, depending on
  daylight saving. Oracle emails notices to the owner (`customer_contacts`).
- **Expect**: the database restarts during the window, and apps reconnect. The next plan and the
  weekly drift check stay empty: version and configuration are ignored (spec 006 FR-007). A
  non-empty plan for `module.mysql` after maintenance is an incident; never apply a plan that
  replaces it (the `allow-destroy` guard blocks it).
- **Change the window**: a one-line PR to `mysql_maintenance_window_start` in
  `stacks/prod/variables.tf` (lower-case day, 24-hour UTC).
- **Backups**: the free system keeps Oracle's own automatic backups. terra sets no backup policy,
  because Oracle refuses one on an Always Free system (spec 006 research R5). pons's nightly dump to
  R2 is the real backup.

## mysql-unreachable

- **Means**: an app, Keycloak, Kill Bill or a pons job cannot connect to `10.10.2.20:3306`.
- **Do**:
  1. Check the system: `oci mysql db-system get --db-system-id <mysql_id>` (`lifecycle-state`
     ACTIVE; UPDATING means maintenance, see `mysql-maintenance`).
  2. Check the network: the `mysql` NSG still has its one rule (TCP 3306 from `db-client`), and
     the calling server is in `db-client` (`servers` map, `db_client = true`).
  3. From `app` over Access SSH, run the greeting check; a line with the MySQL version means the
     path and the service are up:
     `timeout 5 bash -c 'exec 3<>/dev/tcp/10.10.2.20/3306; head -c 128 <&3' | strings`.
  4. If the system is ACTIVE and the greeting answers, the problem is in the client's credentials
     or configuration (pons). Otherwise look at the DB system's work requests in the console, and
     open an Oracle support request if the system is FAILED.

## media-storage

- **Alarm**: `prod-media-storage`, severity **WARNING**, topic `prod-alerts` (spec 007 FR-016).
- **Means**: the buckets in `ai/prod` (`ai-media-prod`, `ai-media-staging`) hold more than 15 GiB
  together, kept previous versions of prod files included. The free allowance is 20 GiB across the
  tenancy; past it Oracle charges by use.
- **Do**:
  1. Find which store grew: `oci os bucket get -bn <bucket> --fields approximateSize` for each.
  2. Find what grew: `oci os object list -bn <bucket> --all --prefix <prefix>` for current files,
     and `oci os object list-object-versions -bn ai-media-prod --all` for kept versions. Large
     files overwritten often fill prod's history: each version is kept for 30 days.
  3. Clean up with the app owners (staging test data first). To free space at once, remove old
     prod versions early with an owner credential (the app key cannot):
     `oci os object delete -bn ai-media-prod --name <name> --version-id <version>`. Never remove a
     current version this way.
  4. Unfinished uploads are abandoned after 7 days by the lifecycle rule and are not in the
     alarm's metric; `oci os multipart list -bn <bucket>` shows any in progress.
  5. If the data is real and still growing, record an ADR to pay for storage (constitution II)
     before 20 GiB, in its own brief with its monthly cost.
- **Note**: the alarm sums `StoredBytes` over the compartment (research R7). If the first check
  after real data showed the sum wrong and the per-bucket fallback is in use, it fires when one
  store alone passes 15 GiB; check both stores either way.

## media-restore

- **Means**: a prod file was overwritten or deleted by mistake and must come back. Prod keeps every
  previous version for 30 days after it stops being current; staging keeps none.
- **Do**:
  1. List the file's versions: `oci os object list-object-versions -bn ai-media-prod --prefix <name>`.
     A deleted file shows a delete marker as its latest entry.
  2. Copy the chosen version back as the current one (owner credential):
     `oci os object copy -bn ai-media-prod --source-object-name <name> --source-version-id <version> --destination-bucket ai-media-prod --destination-object-name <name>`.
     pons or the app can do the same with the prod key through the S3 API: `CopyObject` with
     `versionId` and `MetadataDirective=REPLACE` (OCI refuses a copy onto the same name that keeps
     the metadata, `InvalidArgument`).
  3. Check the content, then tell the app owners; nothing in Terraform changes.
- **Limits**: after 30 days the version is gone; older files come only from backups (pons). The
  app key can delete current files but not previous versions, so a stolen key cannot erase the
  history either (spec 007 FR-007a).

## media-key-rotate

- **Means**: a media-storage S3 key is due (yearly) or may be exposed (`key-exposure`: rotate
  first).
- **Do**: follow the root README "Rotating keys" row for `app-storage-*`: a bootstrap `apply` with
  `replace` on the identity's customer secret key revokes the old key and writes a new version of
  `pons-media-prod-s3` or `pons-media-staging-s3`; then re-run pons so the apps read it. No code
  change, and no person sees the key.
- **Check**: `PONS_PROFILE=<pons> scripts/media-proof.sh` passes with the new key.

## registry-storage

- **Alert**: a message titled `WARNING: object storage above 16 GiB (runbook registry-storage)` from
  the `prod-alerts` topic, sent by the daily `registry-cleanup` run, which then fails at "Check
  storage". Severity **WARNING** (spec 015 FR-019, research R8).
- **Means**: fabrica's registry images plus the two media stores (`ai-media-prod`, `ai-media-staging`)
  hold 16 GiB or more. Oracle bills images as object storage, so they are taken to share the free
  20 GiB; past it Oracle charges about 0.0255 USD per GB-month. The state stores (a few MB, compartment
  `terraform`) are not counted. The media stores also have their own alarm ([media-storage](#media-storage)).
- **Do**:
  1. Read the run's summary: it gives the registry and media totals and every image with its decision.
  2. If the registry grew: look for an app whose images got much larger, or for many releases younger
     than 30 days. Old images are removed only after 30 days; to free space at once, delete versions
     that are neither deploy-labelled nor among the newest 5 with the owner's credential:
     `oci artifacts container image delete --image-id <ocid>` (never one with `prod`, `prod-previous`,
     `staging` or `staging-previous`). In `fabrica/sites`, delete only fingerprints that
     `scripts/pons-protected.py <pons checkout>` does not print.
  3. If media grew: follow [media-storage](#media-storage).
  4. If the data is real and still growing, record an ADR to pay for storage (constitution II) before
     20 GiB, in its own brief with its monthly cost.
- **If the step failed with an error** (no warning message): a size was missing or a call was refused;
  see [registry-cleanup-failed](#registry-cleanup-failed).

## registry-cleanup-failed

- **Alert**: the daily `registry-cleanup` workflow failed at "Clean up images" (GitHub notifies the
  schedule's last editor). Severity **WARNING**: nothing is lost, old images just stay.
- **Means**, by the log line:
  - `would delete every labelled image` or `more than MAX_DELETIONS`: a guard stopped the run before any
    delete. Usually a wrong listing, or a big release burst. Check the decisions in the summary; if they
    are right, start the workflow by hand with `dry_run` unticked once (it still stops above 20), or
    delete the extra images with the owner's credential.
  - `listing images failed` / `reading image` / `deleting image`: Oracle refused or failed a call. Check
    the `registry-cleanup` key and its policy (`terraform output identity_policies` in bootstrap), and
    Oracle's status page. If a delete was refused, research V4 failed: record it in the proof.
  - `Set the variable PROD_COMPARTMENT_ID`: set it on the `registry-cleanup` environment
    (`docs/github-settings.md`).
  - `pons's version files could not be read: this run deletes nothing` (a warning, the run passes): GitHub
    could not reach `Okoyenta/pons`, or `scripts/pons-protected.py` refused a file (its line names which).
    Nothing is lost; old images stay one more day. If it repeats, check pons's `environments/*/versions.yml`
    on `main` with `scripts/pons-protected.py <pons checkout> main`, and tell pons's owner.
- **Never** lower `KEEP_NEWEST` below 5 or the scheduled `MIN_AGE_DAYS` below 30, or drop a deploy label
  from `scripts/registry-cleanup.sh`: `scripts/tests/registry-cleanup.test.sh` fails, and an image in
  use could go (spec 015 FR-011, FR-014).

## registry-image-restore

- **Means**: a version that a server runs or needs was deleted (by the clean-up, by hand, or by a leaked
  publishing token if research V3 failed). A server rebuild or deploy fails with "manifest unknown".
- **Do**, in order:
  1. **Within 48 hours**, restore it with the owner's credential:
     `oci artifacts container image restore --image-id <ocid>` (find the id with
     `oci artifacts container image list --compartment-id <ai/prod> --all --lifecycle-state DELETED`).
  2. Otherwise rebuild the same release in fabrica and publish it again. The fingerprint may differ, so
     give pons the new one.
  3. Or roll the server forward to a kept version (fabrica moves the deploy labels; pons deploys).
- **Then** find why: a version in use without a deploy label means fabrica did not move the labels
  (`docs/fabrica/image-registry.md`). Check every running fingerprint carries one:
  `crane digest <repo>:prod` against what pons deployed.

## registry-token-rotate

- **When**: yearly (`terraform output key_inventory` in bootstrap shows the date), or at once after a
  suspected leak. The two tokens rotate separately.
- **The inputs** are the GitHub repository variables `REGISTRY_PUBLISH_TOKENS` and
  `REGISTRY_FETCH_TOKENS` (Settings, Secrets and variables, Actions, Variables): each a JSON list of one
  or two labels. Unset means `["1"]`. The **last** label is the one written to the secret. They hold no
  secret.
- **How to apply**: as for [alert-mail-rotate](#alert-mail-rotate): start `apply.yml` with root
  `bootstrap` and the counts below.
- **Routine** (publishing token; the fetching token in brackets):
  1. Set the variable to the current label and a new one, for example `["1","2"]`. Apply. Expected:
     1 to add, 1 to change (the secret), 0 to destroy.
  2. Copy the new `registry-publish` secret's `token` into `REGISTRY_TOKEN` of fabrica's `release`
     environment (read it with the owner's OCI profile straight into `gh secret set`, never printed)
     and run one release or test push. [pons re-reads `pons-registry-fetch` and logs every production server in again.]
  3. Prove the new token: `scripts/registry-proof.sh` (cases 1 and 7).
  4. Set the variable to the new label alone, `["2"]`. Apply. Expected: 0 to add, 0 to change, 1 to
     destroy.
  5. `SECRET_STAGE=PREVIOUS scripts/registry-proof.sh`: the old tokens are refused.
- **After a leak**:
  1. Set the variable to a new label alone. Apply. Expected: 1 to add, 1 to change, 1 to destroy. Until
     step 2, fabrica's releases fail [servers cannot fetch new versions; running containers keep
     running].
  2. As routine step 2.
  3. Publishing leak: list recent versions and look for any fabrica did not publish
     (`crane ls <repo>`, Oracle's audit log for the old token's user). Fetching leak: the images could
     have been read; nothing in them may be secret (fabrica's rule).
- Any other count: stop and read the plan. Never reuse a label. **Never delete a variable once set**:
  unset means `["1"]`, which would replace the live token.
- The `registry-cleanup` API key rotates like the other CI keys: [login-key-rotate](#login-key-rotate).

## registry-unreachable

- **Means**: a deploy or a server rebuild fails to fetch from `ocir.<region>.oci.oraclecloud.com`
  (timeouts, 5xx). Running containers are not affected.
- **Do**:
  1. Check Oracle's status page for Container Registry in Frankfurt.
  2. From the server: `getent ahosts ocir.eu-frankfurt-1.oci.oraclecloud.com` and a fetch with curl. A
     401/403 means the login, not the registry: see [registry-token-rotate](#registry-token-rotate).
  3. Check the prod route table still sends Oracle services to the service gateway (`terraform plan` on
     prod shows no change).
- Nothing in terra is changed to fix an outage; wait, or hold deploys.

## registry-app-add

- **Add an app**: one entry in `apps` in `stacks/prod/registry.tf` (name: 3-40 lower-case letters,
  digits and dashes; a one-line description). The PR plan adds exactly 1 repository. Apply it before
  fabrica's first push of that app: a push to an unlisted app is refused, and Oracle never creates
  one. The two tokens work on it with no other change.
- **Remove an app**: first move every server off it (pons) and confirm nothing runs its fingerprints.
  Removing the entry deletes the repository and every image in it, so the plan is blocked unless the PR
  carries the `allow-destroy` label and states why ([allow-destroy](#allow-destroy)).
- **Rename**: not in place. Add the new name, publish there, move the servers, then remove the old one.

## r2-usage

- **Alert**: the weekly `drift` run fails at "Fail on R2 usage" and opens or comments on the issue
  `R2 storage above <n> GB (runbook r2-usage)`. Severity **WARNING** (spec 008 FR-016). Cloudflare
  offers no R2 usage alert on this plan, so this check is the only guard: the OCI budget never sees
  Cloudflare charges (research R4).
- **Means**: total R2 Standard storage in the account (both backup stores, unfinished uploads
  included) passed `r2_usage_alert_gb` (8 GB). The free tier is 10 GB-month; past it R2 charges
  0.015 USD per GB-month (0.0185 from 2027-03-15).
- **Do**:
  1. Find which store grew, in the dashboard (read only) under R2, or with the owner's credential:
     `aws s3 ls --summarize --recursive s3://ai-backups-prod --endpoint-url https://<account>.r2.cloudflarestorage.com`.
  2. Ask what changed in pons: more databases, larger dumps, a job running more often than nightly,
     or backups no longer compressed.
  3. Fix it in pons first (compress, back up less often, drop what need not be kept). In terra the
     one lever is retention: lower `expire_days` (and, for prod, `lock_days` with it) in
     `stacks/global/backups.tf` by PR. Prod's lock means a backup cannot be removed before its
     `lock_days` pass; a lower value applies to objects from then on.
  4. If the data is real and still growing, record an ADR to pay for storage (constitution II)
     before 10 GB, in its own brief with its monthly cost.
- **If the step failed with exit 2** (an API error, not usage): the read token may lack R2 read, or
  the metrics endpoint changed (research R4 verify); fix the token in bootstrap or switch the
  script to the GraphQL fallback.

## backup-restore

- **Means**: a database or other data must come back from an off-cloud backup in R2
  (`ai-backups-prod` keeps 30 days, `ai-backups-staging` 7). The restore procedure itself is pons's;
  this entry covers the store.
- **Do**:
  1. List the backups with the owner's credential, or with pons's key from the vault:
     `aws s3 ls s3://ai-backups-prod/<prefix>/ --endpoint-url https://<account>.r2.cloudflarestorage.com --region auto`.
  2. Download the chosen backup and follow pons's restore playbook. Never restore by overwriting a
     backup in place: prod backups are locked for 30 days, and overwrites fail with 409
     `ObjectLockedByBucketPolicy`.
- **Removing a prod backup early** (for example erasure on a customer's request): no key can, until
  its 30 days pass. Lower `lock_days` for prod in `stacks/global/backups.tf` by a reviewed PR
  stating why, apply, then delete the object with the owner's credential, and restore `lock_days`
  in a follow-up PR. Staging backups can be deleted with the staging key at any time.
- **Limits**: a prod backup is deleted at the first lifecycle run after day 30 (a day or two late at
  most); older data exists only if pons copied it elsewhere.

## backup-key-rotate

- **Means**: an R2 backup key is due (yearly) or may be exposed (`key-exposure`: rotate first).
- **Do**: follow the root README "Rotating keys" row for Cloudflare tokens: a bootstrap `apply`
  with `replace` = `module.cloudflare_token["r2-backup-prod"].cloudflare_account_token.this` (or
  `r2-backup-staging`) revokes the old token, and with it the S3 key derived from it, and writes a
  new version of `pons-r2-backup-prod` or `pons-r2-backup-staging`; then re-run pons so the backup
  jobs read it. No code change, and no person sees the key.
- **Check**: `PONS_PROFILE=<pons> scripts/backup-proof.sh` passes with the new key.
- **Exposure**: a leaked prod key can read every prod backup (full copies of the databases) but
  cannot delete or overwrite one (the lock); a leaked staging key can also delete staging backups.
  Rotate first, then check the stores' contents.

## uat-test

- **When**: a pull request changes a server-level path (`scripts/server-level-paths.txt`: the network
  and server modules and `stacks/uat`). The `checks` job `uat-required` sets the commit status
  `uat-tested` to failure "needs uat create on <sha>" (constitution VI; spec 005 FR-014).
- **Do**:
  1. Actions, `uat`, "Run workflow", "Use workflow from" the PR branch, action `create`. It refuses if
     a uat exists; destroy that one first.
  2. Read the handover in the run summary (SSH hostname, private IP, tags, compartment, the uat
     `pons-access-ci` secret id) and run pons against the uat server.
  3. Put the create run and the pons run links in the PR's "Server-level change" box.
  4. Run `uat` with action `destroy` from any branch (the destroy uses the commit that created the
     uat). If you forget, the reaper destroys it after 3 hours.
- **Reading the status**: `uat-tested` success "uat create succeeded on this commit" means a create
  ran on the PR's head commit; success "not server-level" means no test is needed. A new push
  needs a new create. A run is free within the 4-core, 24 GB allowance (spec 005).

## uat-nat-limit

- **When**: `uat.yml create` failed with the NAT gateway limit (the run names this entry).
- **Means**: the tenancy's NAT gateway limit in the region is used up (prod holds one; uat needs its
  own, spec 005 research R4).
- **Do**:
  1. Run `destroy` to remove what the failed create made.
  2. OCI Console, Governance, Limits, Quotas and Usage, service VCN, "NAT gateway count": if the limit
     is 1, file "Request a service limit increase" for 3 (prod, uat, dev). Record the dates in
     `docs/proofs/0005-uat-environment.md`.
  3. Never route uat through prod's NAT gateway or give uat an internet gateway.

## uat-reaper-failed

- **When**: a `uat-reaper` run failed (GitHub emails the last editor of its schedule; the Actions tab
  shows it red).
- **Means**: an expired uat may still be running and costing money.
- **Do**:
  1. Read the run: the step "How old is the uat" lists what ai/uat holds with OCI's creation times.
  2. Re-run the reaper, or run `uat.yml destroy`. If a destroy fails, read its error: a lock held by
     another uat run clears when that run ends (`lock-stuck` if not).
  3. If Terraform cannot destroy something, follow `uat-orphan`.

## uat-orphan

- **When**: a uat destroy ended with "ai/uat still holds a VCN or instance".
- **Means**: something exists in ai/uat that the uat state does not hold (a failed create, or a
  manual change). It keeps costing money and blocks the next create.
- **Do**:
  1. The run lists the orphans with their names and creation times.
  2. If the uat state still holds them, run `destroy` again.
  3. If not, bring them into the uat state with `import` blocks on a branch (never `terraform state`
     or a real-backend import from a laptop), press create from that branch, then destroy.
  4. Only if that fails: delete them in the OCI Console, compartment `ai/uat` only (instances first,
     then the VCN and its gateways), and record the date and why here (constitution I exception
     record). Never touch `uat-vault`, its key, the secrets or `uat-alerts`: they are global's.

## dev-power

How the dev server is started and stopped (spec 010). Since 2026-12-28 it runs non-stop: nothing
stops it but the stop button.

- **Start**: Actions, `dev`, Run workflow from `main`, action `start`. The run ends with dev running
  and lists `https://vscode.appliedintelligent.com` (VS Code), `https://code.appliedintelligent.com`
  (T3 Code) and `ssh-dev.appliedintelligent.com`; all ask
  for the Cloudflare login.
- **Stop**: the same with action `stop`. There is no nightly stop (removed 2026-12-28, spec 010
  session 2026-12-28): dev runs until someone presses stop.
- **Credential**: the `dev-operator` key in the `dev-operator` environment (accepts `main` only). It
  can start and stop dev instances and manage dev alarms (never move them), nothing else (spec 001 FR-014 as amended).
  The environment also holds the variable `DEV_COMPARTMENT_ID`, the OCID of `ai/dev`
  (`terraform -chdir=stacks/dev output -raw compartment_id`, or bootstrap's `compartment_ids.dev`);
  it is not a secret.
- **Quiet stops**: before stopping, the script suppresses the `dev-dev-down` alarm for 89 days (OCI
  allows at most 90). Nothing renews it while dev stays stopped: after 89 days stopped, press stop
  once more, or the alarm may email that dev is down. A start keeps it for 10 minutes after dev
  runs, while the agent's first metrics arrive, then removes it. OCI allows one suppression per alarm
  and cannot change one, so a renewal is delete-then-create: a gap of seconds in which a stray down
  email is possible but unlikely. The alarm itself never changes, so
  drift stays clean. Suppressions are visible in the OCI Console under the alarm; do not edit them.
- **Never drift**: plans and applies never start or stop dev; the weekly drift check plans dev and a
  running or stopped server never shows. A dev apply that creates or replaces the server stops it
  once its first boot has brought the tunnel up.
- **Cost**: 0 USD within the 4-core, 24 GB and 200 GB free allowance (spec 010 clarification Q2). If
  the 1 USD budget alert fires, it is an incident: check the invoice for dev hours.

## dev-power-failed

- **When**: a `dev` run failed (GitHub emails whoever pressed the button), or `apply.yml`'s step "Stop the new dev server after its first boot" failed.
- **Means**: dev may be in the wrong state: running when it should be stopped, or not running when you wanted it.
- **Do**:
  1. Read the run's error. Exit 3, "no Arm capacity": OCI has no free A1 capacity right now; try
     start again later. Exit 2, "expected one dev-dev instance" or "one dev-dev-down alarm": the dev
     stack is not applied as expected; plan dev and compare with `main`.
  2. "Set the variable DEV_COMPARTMENT_ID": add it to the `dev-operator` environment (see
     `dev-power`).
  3. Other OCI errors (authorisation, timeout): re-run the workflow once. If authorisation fails,
     check the bootstrap rights for `dev-operator` with `scope-proof.yml`.
  4. After the first-boot step failed with "tunnel not healthy": the server was stopped anyway;
     follow `tunnel-down` after starting it.

## server-replace

- **When**: a prod server needs a change OCI cannot make in place, such as a smaller disk (disks
  grow but never shrink; OCI's minimum is 50 GB). First case: `workers` from 100 GB to 50 GB
  (2026-12-10), so app, workers, dev and a uat run fill the free 200 GB.
- **Means**: the server is destroyed and created again. **Everything on its disk is lost.** Its
  tunnel token stays in the vault, so the new server rejoins the same tunnel at first boot; its
  private IP may change (pons finds servers by tags); its alarms follow the new instance.
- **Do**:
  1. Back up what the server holds (for `workers`: the AI PostgreSQL database with pons's backup job
     to R2, and any monitoring data you want to keep), or record that it holds nothing yet.
  2. PR changing the `servers` entry, with the `allow-destroy` label; a uat run from the branch.
  3. After merge, `apply.yml` root `prod`, `replace` = `module.server["<role>"].oci_core_instance.this`,
     and the counts of that replacement plan. The plan on the PR shows the size as an in-place
     change, which OCI would refuse; only the `replace` run is applied. Read its counts in the run's
     summary first: start it with deliberately wrong counts, it stops before applying and shows the
     real ones.
  4. Wait for the tunnel to turn healthy (`ssh-<role>`), then run pons for that role and restore
     the backup.
  5. Record the run and the new private IP in the spec's proof file.
