# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Current state

Milestone 1 (bootstrap and the change pipeline, `specs/001-bootstrap-change-pipeline`) is in
code: `bootstrap/`, seven modules, `checks`/`plan`/`apply`/`scope-proof` workflows. Its first run
and proofs are owner steps still to do. Spec 002 (`specs/002-global-budget-domains`) is live:
`stacks/global` holds the 20 USD tenancy budget, the adopted zone appliedintelligent.com with all
records, always-HTTPS and TLS 1.2, and `drift.yml` plans it weekly. Spec 003
(`specs/003-prod-network`) is in code: `modules/network` (reused unchanged by uat/dev) and
`stacks/prod` with the prod VCN, emptied default security list, `internal`/`db-client`/`mysql` NSGs
and a closed bastion `prodbastion`; `drift.yml` plans prod too and `plan.yml` has the
`allow-destroy` guard. Its apply and proofs are owner steps. The region allows one NAT gateway and
prod holds it; uat/dev egress is open for their briefs (a hub NAT is impossible in OCI, research
R1). A bastion session needs `<env>-sl-bastion` (TCP 22 out to the network only) beside the empty
default list: proved on uat on 2026-12-17 (T048). Spec 004 (`specs/004-prod-servers`) is in code: modules `server`, `tunnel`, `access`,
`uptime-monitor`; prod's `servers.tf` (`app` and `workers`, 1 core and 6 GB each) with the free-tier
validation; one tunnel per server whose token lives only in the prod vault
(`server-<role>-tunnel-token`, read at first boot by the instance); Access policies `prod-people` and
`prod-ci` (token in the vault as `pons-access-ci`); alarms, tunnel and token-expiry alerts and paused
site monitors; and the capacity retry in `apply.yml`. Prod owns the apex and the tunnel hostnames
(global accepts them through `records_owned_elsewhere`). Its three PRs, applies and proofs are owner
steps. Spec 005 (`specs/005-uat-environment`) is in code: `stacks/uat` (prod's network and server
modules, its own NAT gateway, one server `uat`, no Cloudflare provider, no remote state), the
permanent uat tunnel, `ssh-uat` Access, `uat-ci` token and `uat-alerts` topic in
`stacks/global/uat.tf`, `uat.yml` (create/destroy from any branch, handover, `uat-tested` status),
`uat-reaper.yml` (age from OCI creation time), the `uat-required` job in `checks.yml`, and the
narrowed `terraform-uat` credential (spec 001 FR-011 amended so everyday may write the uat secrets
and topic). Owner steps: raise the NAT gateway limit to 3, the `uat` GitHub environment, the
bootstrap and global applies, and the proofs. Spec 006 (`specs/006-prod-mysql`) is in code: `modules/mysql`
and `stacks/prod/mysql.tf` (the `MySQL.Free` main database at 10.10.2.20 in the data subnet, `mysql`
NSG only, deletion-protected, maintenance `sun 05:00` UTC, version/configuration/admin
password/AD in `ignore_changes`), the generated admin password in the prod vault as
`pons-mysql-admin` (pons may read it), the 70% storage alarm, trivy TERRA-OCI-009 and
`scripts/tests/mysql-lifecycle.test.sh`; bootstrap narrows every server's secret read to `server-*`.
Owner steps: the bootstrap apply and its uat check, the prod apply, the proofs
(`docs/proofs/0006-prod-mysql.md`). Linked pons work: databases and users, `mysqld_exporter`, the
admin rotation playbook. Spec 007 (`specs/007-prod-media-storage`) is in code: `modules/storage` and
`stacks/prod/media.tf` (private `ai-media-prod`, versioned with previous versions deleted after 30
days, and `ai-media-staging`, unversioned; both abandon unfinished uploads after 7 days; the
`prod-media-storage` alarm at 15 GiB), outputs `media_buckets` / `media_s3_endpoint` /
`object_storage_namespace`, and `scripts/media-proof.sh`. In bootstrap,
`modules/storage-service-identity` lets Object Storage run those rules, and the prod media key can no
longer delete previous versions. The S3 keys stay bootstrap's, in the prod vault as
`pons-media-prod-s3` / `pons-media-staging-s3`, never outputs. Owner steps: the bootstrap apply (before
prod), the prod apply, the proofs (`docs/proofs/0007-prod-media-storage.md`) and the day-32 cleanup
check. Linked pons work: the apps' S3 configuration per Compose project. Spec 008
(`specs/008-r2-backups-pages`) is in code for its backups half (PR 2a):
- `modules/r2` and `stacks/global/backups.tf`: R2 stores `ai-backups-prod` (expire 30 days, locked
  30 days, so backups need unique names) and `ai-backups-staging` (expire 7 days). Their keys are
  bootstrap's tokens, in the prod vault as `pons-r2-backup-*`.
- `drift.yml` checks R2 usage against 8 GB (`scripts/r2-usage.sh`).
- `plan.yml`'s `allow-destroy` guard also covers global's R2 and Pages resources.
- Bootstrap's read-only token reads R2 and Pages (PR 1, applied).

The sites half (PR 2b) waits until the owner settles the site and blog domains. That covers
`modules/pages`, `sites.tf`, `www` moving to the site, and the site monitors. It is kept on the
local branch `008-global-sites-wip`.

Owner steps: the global apply, `scripts/backup-proof.sh`, `docs/proofs/0008-r2-backups-pages.md`,
and the day-8/day-31 expiry checks. Linked pons work: backup jobs with unique names. Spec 009
(`specs/009-monitoring-heartbeat`) is in code: `modules/heartbeat` and `stacks/prod/heartbeat.tf`, a
Better Stack heartbeat for Alertmanager (signal every 60 s, alert after 5 minutes of silence),
created **paused** (`monitoring_heartbeat_enabled = false`). Its address is a credential: it is
only in the prod vault as `pons-betterstack-heartbeat` (bootstrap lets pons read it), the output is
`monitoring_heartbeat_secret_id`, and `scripts/tests/heartbeat-address.test.sh` fails if an output
carries it. Owner steps: the bootstrap apply, the prod apply, the proofs
(`docs/proofs/0009-monitoring-heartbeat.md`), then PR 3 setting `monitoring_heartbeat_enabled =
true` once signals arrive. Linked pons work: Alertmanager's watchdog route to the address. Spec 010
(`specs/010-dev-server`) is in code in three PRs: PR 1 (bootstrap: `dev-operator` may update dev
alarms, except create/delete/move, to suppress `dev-dev-down`; pons reads `pons-access-ci` in
`ai:dev`), PR 2 (global accepts `ssh-dev` and `code` as dev's), PR 3 (`stacks/dev`: prod's modules
unchanged, VCN 10.30.0.0/16 with its own NAT, server `dev-dev` 1 core/6 GB/50 GB, tunnel with
`ssh-dev`, `code.appliedintelligent.com` (T3 Code) and `vscode.appliedintelligent.com` (VS Code,
code-server) behind Access, `dev-alerts`; `dev.yml` start/stop
buttons (no nightly stop since 2026-12-28: dev runs non-stop) through `scripts/dev-power.sh` with the `dev-operator` credential;
`apply.yml` stops a newly created dev server after its first boot via `scripts/dev-first-boot.sh`;
`drift.yml` plans dev). dev's running state is never configuration
(the server module never sets `state`). Cost 0 USD. Owner steps: the bootstrap and global applies,
the `DEV_COMPARTMENT_ID` variable on the `dev-operator` environment, the dev apply, the proofs
(`docs/proofs/0010-dev-server.md`). Linked pons work: the `dev` role serving T3 Code (3773) and
code-server (8080) on the ports in `stacks/dev/servers.tf`; the contract is `docs/pons/dev-role.md`.
Spec 011
(`specs/011-split-pons-credentials`) splits pons's credentials. `pons` with login key `pons-ci` is
production only; `pons-uat-dev` with `pons-ci-uat-dev` is uat and dev only (their inventory and
`pons-access-ci` in each). It is applied and proved
(`docs/proofs/0011-split-pons-credentials.md`). The keys in `stacks/{uat,dev}/keys` are guarded by `scripts/tests/login-keys.test.sh`. A `pons-*` secret added to
`pons_secret_names` also goes in `pons_prod_secrets` in `scripts/scope-proof.sh`. The running dev server has
the new key, and pons's GitHub environments hold the private halves, the production set only where
`main` alone is accepted. Standing rule for pons: no push-capable git credential on dev; the contract
is `docs/pons/credentials.md`. Open: pons's first inventory run and first uat playbook run.
Spec 012 (`specs/012-alert-mail`) is applied: global holds the sending subdomain
`alerts.appliedintelligent.com` on OCI Email Delivery (in `ai/prod`), its DKIM key `terra-202612`, the one
sender `monitoring@alerts.appliedintelligent.com` and its SPF/DKIM/DMARC (`p=reject`) records, merged into
the zone in `domains.tf` (no MX; the domain's own mail is untouched). prod holds six `prod-alert-mail-*`
alarms (`modules/mail-alarms`). bootstrap's identity `alert-mail` may only send from that address; its SMTP
credential is in the prod vault as `pons-alert-mail-smtp`, read by pons only. Its labels come from the
repository variable `ALERT_MAIL_CREDENTIALS` (unset = `["1"]`; never delete it once set; runbook
`alert-mail-rotate`). The provider does not mark the SMTP password sensitive: plan logs go through
`scripts/plan-comment.sh --redact-only`, and `scripts/tests/alert-mail.test.sh` guards logs and outputs.
OCI leaves DB and OAuth2 client credentials enabled on every user, and the provider cannot switch them off.
None exist. Owner steps: inbox and header check, proofs in `docs/proofs/0012-alert-mail.md` (pons scope,
alarm triggers, one rotation). Linked pons work: `docs/pons/alert-mail.md`.
Spec 013 (`specs/013-backup-heartbeats`) is applied (2026-12-15, #85, #86): `stacks/prod/backup-heartbeats.tf` calls
`modules/heartbeat` six times, one Better Stack heartbeat per pons backup job (MySQL and PostgreSQL,
prod and staging, nightly, alert after 30 h; settings export weekly, 8 days; restore drill every 31
days, 33 days). CRITICAL for prod data, WARNING otherwise; runbook `backup-silent`. All are created
**paused**; each is switched on by its own key in `backup_heartbeats_enabled` (a `map(bool)` whose
keys are validated: an object with optional attributes silently drops a misspelt key). Each address
is only in the prod vault (`pons-betterstack-backup-*`, `pons-betterstack-settings-export`,
`pons-betterstack-restore-drill`); the output `backup_heartbeat_secret_ids` gives the ids, and the
plan fails above `betterstack_free_heartbeats` (10; 7 used). Owner steps: the rest of the proofs
(`docs/proofs/0013-backup-heartbeats.md`), then one switch-on PR per job. Linked pons work: jobs signal only on success (`docs/pons/backup-heartbeats.md`).
Spec 014 (`specs/014-auth-addresses`) is applied (2026-12-15; #90 global, #89 prod, after #91 fixed the alert-mail DKIM record's form that failed every global plan): global accepts `auth` and `auth-admin`
as prod's (PR 1); prod routes both through the `app` tunnel to Caddy on port 80 (PR 2). `auth` is
public (Keycloak's sign-in for every product); `auth-admin` is behind Access for the owner only (CI
refused). A route's optional `monitor` (`path`, `keyword`, `runbook_entry`) sets its outside check:
`auth` is checked for `"UP"` on `/health/ready`, runbook `sign-in-down`. The single
`sites_monitored` switch became `site_monitors_enabled`, a `map(bool)` by hostname (a misspelt key
fails the plan); all three site monitors are paused. `auth` answers Cloudflare 502 like the apex until pons deploys Caddy. Owner steps: the rest of the
proofs (`docs/proofs/0014-auth-addresses.md`), then PR 3 switching `auth` on once pons serves the
readiness page. Linked pons work (brief 6): `docs/pons/auth-addresses.md` (publish only
`/health/ready`, refuse `/admin` on `auth`).
Spec 015 (`specs/015-app-image-registry`) is in code: private Oracle Container Registry repositories
`fabrica/<app>` in `ai/prod` from the `apps` list in `stacks/prod/registry.tf` (`modules/registry`, never
public; first app `pons-test`). Bootstrap adds `registry-publish` and `registry-fetch` (auth tokens only;
`ci-identity` gained `auth_tokens`/`auth_token_secret`, rotated by the repository variables
`REGISTRY_PUBLISH_TOKENS` / `REGISTRY_FETCH_TOKENS`), secrets `registry-publish` (owner → fabrica) and
`pons-registry-fetch` (pons), the delete-only `registry-cleanup` identity, and `repos` rights in `ai:prod`
for the everyday credentials. Oracle's retention is console-only, so `registry-cleanup.yml` runs
`scripts/registry-cleanup.sh` daily (keeps deploy labels `prod`/`prod-previous`/`staging`/`staging-previous`,
the newest 5 and anything under 30 days; owner-approved 2026-12-15) and `scripts/registry-storage.sh` warns
through `prod-alerts` at 16 GiB of registry plus media. Open risk: Oracle gives push and delete the same
permission; deletes are refused by operation name (research V3). Applied 2026-12-15: bootstrap (#93, #95
with #96 creating API keys only after the capability change, #97 splitting the publisher's policy) and prod
(#94, `fabrica/pons-test`); the `registry-cleanup` environment is set and its dry run passed. fabrica's
`release` environment holds the publishing login (`REGISTRY_USERNAME`/`REGISTRY_TOKEN`, variables
`REGISTRY`/`REGISTRY_PREFIX`). Oracle refused the first publishing token (#97's policy split did not help);
token 2 (`REGISTRY_PUBLISH_TOKENS = ["1","2"]`, run 49657621272) logs in and is in fabrica. **Open:** after
fabrica's first push with it, set `["2"]` and apply bootstrap to remove token 1. Owner steps: the proofs (`docs/proofs/0015-app-image-registry.md`,
`scripts/registry-proof.sh`, which needs a local pons OCI profile and `crane`). Linked work: pons brief 7
(`docs/pons/image-registry.md`), fabrica build step 3 (`docs/fabrica/image-registry.md`).
Spec 016 (`specs/016-product-addresses`) is in code: one entry per product in `stacks/products.yaml`
(first `lumen: {}`), read by global and prod through the resource-less `modules/products` (typed `any`
with attribute names validated; names 2–30 characters, not ending in `-api`/`-staging`). Global
(`products.tf`): Direct Upload Pages projects `<p>` and `<p>-staging` (`modules/pages`, from the 008 WIP
branch) with custom domains and proxied CNAMEs, the API names accepted as prod's, and a clash check;
output `web_apps`. Prod (`products.tf`): `<p>-api` and `<p>-api-staging` public on the `app` tunnel to
Caddy, one paused `<p>-api` keyword monitor (`/health`, `"status":"ok"`, runbook `api-down`, switched
on in `site_monitors_enabled`), output `product_apis`, and a plan failure past Better Stack's free 10
monitors (`betterstack_free_monitors`, 3 reserved in `betterstack_monitors_elsewhere`; room for 3 more
products). Constitution X exception: staging and web app addresses get no monitor (plan.md Complexity
Tracking). `changed-roots.sh` plans every root reading `products.yaml`; the `allow-destroy` guard also
covers `cloudflare_pages_domain`. Applied 2026-12-16 (#101 global 6/0/0, #102 prod 3/1/0; Pages names `lumen-49p.pages.dev`,
`lumen-staging-aqu.pages.dev`). Owner steps: the rest of the proofs
(`docs/proofs/0016-product-addresses.md`), the trial draft PR, then the switch-on PR. Linked work:
`docs/fabrica/product-addresses.md` (deploys, `/health`), `docs/pons/product-addresses.md` (Caddy).
Spec 017 (`specs/017-sites-any-domain`) is in code: one entry per domain in `stacks/domains.yaml`, read by
bootstrap, global and prod through the resource-less `modules/site-domains` (typed `any`, attribute names
validated). Bootstrap takes the everyday Cloudflare token's zones from it (the secret
`TF_VAR_EVERYDAY_ZONE_IDS` is gone); global adopts each zone from it (always HTTPS, TLS 1.2) and accepts
`*.<domain>` as prod's; prod routes `*.<domain>` (and the domain itself with `apex: true`) to Caddy on `app`
(`modules/tunnel` input `wildcards`). **Never add `*` to a tunnel's `routes`**: the tunnel uses the first match
and labels are sorted, so it would take over `auth`, `staging` and `ssh-app`. Prod takes the zone id from the
entry, not from global's state, so one PR plans all three roots; apply bootstrap, global, prod. Deleting an
entry fails the plan: use `retired: true` (runbook `domain-add`, `domain-retire`). Hosted sites get no outside
monitor (constitution X exception). `fabrica/sites` holds all site images, and the clean-up keeps
those pons's sites file names (`scripts/pons-protected.py`). Product names may not start with `site-`. Applied: bootstrap #119 and
global #120 needed no apply (empty plans). Owner steps: the prod apply and the proofs
(`docs/proofs/0017-sites-any-domain.md`, `scripts/address-baseline.sh` before and after). Static sites
(pons spec 009) are Pages projects `site-*` that fabrica's workflow `hosted-sites` makes and deletes; terra
manages none of them (constitution I exception, 1.2.0). Linked work: `docs/pons/hosted-sites.md`, `docs/fabrica/hosted-sites.md`.
Spec 018 (`specs/018-dev-ci-runner`) is documents only: dev's contract lets pons install one CI runner for
fabrica on dev (pons brief 10). The walls (`docs/pons/dev-role.md`, W1 to W7) include two a separate user does
not close: the editors' local ports (code-server has no password) and the server's cloud identity, which can
read dev's tunnel token. Only the runner's registration and a `contents: read` job token are allowed there
(`docs/pons/credentials.md`); fabrica's job rules are `docs/fabrica/ci-runner.md`. The owner registers it by
hand, after making fabrica private; never from uat, and never for pons or terra, which are public. Linked
work: pons brief 10, fabrica's workflows.
The repo also holds the Spec Kit setup (`.specify/`, `.claude/skills/`), the
ratified constitution (`.specify/memory/constitution.md`) and the design document
`terra Infrastructure Repository Build Guide.md`. Work is built milestone by milestone following the
guide's "Build order" section, each milestone through Spec Kit:
`/speckit-specify` → `/speckit-clarify` → `/speckit-plan` → `/speckit-tasks` → `/speckit-implement`.

**Precedence:** the constitution overrides the build guide. The guide predates it and is stale in a
few places — follow the constitution where they differ:

- Guide allows `terraform state mv`; the constitution forbids `terraform state` subcommands (use
  `moved` / `import` / `removed` blocks).
- Guide's `network` module lists a `public_subnet_id` output and a `ssh_allowed_cidrs` input, and
  naming examples like `prod-public` / `prod-nsg-web` / `prod-db`. There are no public subnets, no
  SSH ingress and no db server.
- Guide says UAT has "no Tunnel" in one place; every server, uat included, gets its own tunnel
  (constitution III).
- Guide gives each of prod, uat and dev its own NAT gateway; the region allows only one and prod
  holds it (spec 003 research R1).

## What terra is

Terraform for everything rented from OCI and Cloudflare (plus Better Stack monitors) for prod, uat
and dev. It stops at the OS boundary: software on servers is `pons` (Ansible), app code is `fabrica`.
cloud-init does exactly one thing — install `cloudflared` with the server's tunnel token. terra never
creates databases/users inside MySQL or PostgreSQL and never holds app config or app secrets.

## Planned architecture

- `bootstrap/` — first run from the owner's laptop, then its state moves to its own store and it
  runs in CI with approval: `ai` and `ai/prod|uat|dev` compartments, one vault per environment,
  three private versioned state stores (stacks, bootstrap, uat), and every user, group, policy and
  key (spec `specs/001-bootstrap-change-pipeline`).
- `stacks/{global,prod,uat,dev}/` — one Terraform root each, separate state keys
  (`stacks/<name>/terraform.tfstate`) in the native `oci` backend (needs Terraform ≥ 1.12; backend
  credentials passed as partial config, never in the file). Stacks only call modules.
  - `global`: tenancy budget, Cloudflare registrar/zone settings,
    R2 backup buckets, Pages projects.
  - `prod`: VCN 10.10.0.0/16 (app subnet .1.0/24, data subnet .2.0/24), `app` + `workers` servers,
    MySQL HeatWave (`MySQL.Free`), media buckets `ai-media-prod` / `ai-media-staging`, tunnels and
    DNS. Staging is not separate infra — it is a second Compose project on the prod servers.
  - `uat`: VCN 10.20.0.0/16, one throwaway server built with the prod modules; created/destroyed by
    `uat.yml`, reaped after 3 hours by `uat-reaper.yml` (via a `created_at` tag from `time_static`).
  - `dev`: VCN 10.30.0.0/16, one server for T3 Code and VS Code in the browser; no path to MySQL, AI PostgreSQL or prod.
- Cross-stack reads go one way: other stacks read `global` via `terraform_remote_state`; nothing
  reads prod/uat/dev.
- `modules/`: network, server, tunnel, dns, r2, pages, budget, mysql, monitoring, storage. Modules
  never configure providers; each has a `terraform-docs` README.
- **The `servers` map in a stack's tfvars is the single place to add/remove/resize a server**;
  instances, tunnels, DNS, NSG membership, alarms and tags all derive from it.
- Handover to pons is by tags (`env`, `role`, `stack`, `managed_by = "terra"`) — pons uses the
  `oracle.oci.oci` dynamic inventory — and by outputs (private IPs, MySQL endpoint, media bucket
  key, the Better Stack heartbeat's secret id). Credentials are never outputs: the tunnel tokens and the Access
  service token are vault secrets, and the outputs give only their secret ids.
  Changing an output pons depends on requires a linked pons change.

## Non-obvious rules and traps

- **Global stack:** a DNS record or zone created by hand fails every global plan, apply and drift
  check until it is in code (or listed as an exception). Registration settings are verified, not
  written: there is no registrar resource in Cloudflare v5. appliedintelligent.com is registered at
  Spaceship, so its registration is not checked (exception E3). The drift check covers `global`
  only; prod is added by its own brief. A global plan that destroys or replaces an R2 backup store
  or a Pages project needs the `allow-destroy` label (spec 008).

- **Free-tier guard:** prod must fail the plan (a `validation` on `servers` or a `precondition`,
  not a `check` block — `check` only warns) when totals exceed `free_ocpus` (2) / `free_memory_gb`
  (12), or volumes exceed 200 GB. Every server is `VM.Standard.A1.Flex`, Ubuntu 24.04 aarch64,
  boot ≥ 50 GB (OCI refuses less).
- **Security invariants:** `assign_public_ip = false` everywhere; no inbound internet rule in any
  NSG/security list; `are_legacy_imds_endpoints_disabled = true`; all access through Cloudflare
  Tunnel + Access; OCI Bastion enabled but no standing sessions. The VCN has no internet gateway;
  egress via NAT, Oracle services via the service gateway.
- **`ignore_changes`:** instances ignore `source_details[0].source_id` and `metadata["user_data"]`;
  MySQL ignores `mysql_version`, `configuration_id`, `admin_password` and `availability_domain`.
  Never set `mysql_version`, and never change the admin password in Terraform: both force
  recreation (rotation is runbook `mysql-admin-rotate`).
- `prevent_destroy` cannot take a variable — prod is protected by the `allow-destroy` label guard
  in `plan.yml` and the approval on `apply.yml`.
- Cloudflare provider is **v5** (a rewrite): most online examples use v4 resource names — check the
  registry docs.
- No hard-coded OCIDs; look up images, availability domains and the namespace with data sources.
- Every new resource ships with its alerting in the same change (OCI alarms for servers, storage
  alarms for buckets/DB, Better Stack monitor for public hostnames), each alarm with a severity and
  a `docs/runbook.md` entry.
- Any change that can add spend states the monthly cost in the spec and PR.

## Commands (once code exists)

```bash
pre-commit run --all-files                # fmt, validate, tflint, trivy, terraform-docs
scripts/run-tests.sh                      # terraform test (mocks, plan only) on every root/module
terraform -chdir=stacks/<stack> init
terraform -chdir=stacks/<stack> plan
terraform fmt -check -recursive
tflint --recursive
trivy config .
terraform-docs markdown table --output-file README.md modules/<module>
terraform providers lock -platform=linux_arm64 -platform=linux_amd64   # after provider changes
```

Real-resource proofs are not tests: `scope-proof.yml` (workflow_dispatch) and
`scripts/scope-proof.sh <identity>`; results go in `docs/proofs/`.

Spec Kit scripts are bash (`.specify/scripts/bash/`); run them through the Bash tool.

## Working agreements

- `plan` is safe. **Never run `apply`, `destroy`, or a real-backend `import` without the owner's
  explicit approval for that specific change.** Applies to global/prod/dev happen in CI behind the
  `infra-prod` GitHub Environment, never from a laptop. Never use `-auto-approve` on prod,
  `-lock=false` or `-target`.
- Never read or print `*.tfvars`, state files, `.env*` or keys.
- Server-level changes (network, firewall, image, cloud-init, server module) need a uat run from the
  PR branch before merge.
- PR titles describe the real-world change ("Add workers server (1 OCPU, 6 GB)"); one stack per PR
  where possible.
