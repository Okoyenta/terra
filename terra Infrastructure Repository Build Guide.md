# terra: Infrastructure Repository Build Guide

Dec 4, 2026, updated Dec 14, 2026 to show what was built · @Evaristus Okoyenta

## Summary

terra is the Terraform repository that creates everything we rent from Oracle Cloud (OCI) and Cloudflare, plus the Better Stack monitors: servers, networks, firewalls, the managed MySQL, DNS, Cloudflare Tunnels and Access, OCI media buckets, R2 backup buckets and budget alerts. It stops at the operating system boundary. Once a server exists and is reachable, pons takes over and installs software on it.

The goals for the first version, and where they stand:

- Production runs on Arm servers inside the OCI Always Free allowance, sized by variables. **Done:** `app` and `workers` (1 core, 6 GB, 50 GB each) run in prod.
- The infra UAT server can be created and destroyed from a GitHub Actions button. **Done:** `uat.yml` and the hourly `uat-reaper.yml`.
- Every change goes through a pull request with a plan, and production applies need an approval. **Done:** `plan.yml` on every PR; `apply.yml` runs only when the owner starts it from `main` and types the counts of the plan they reviewed.
- Nothing in terra holds an app secret or app configuration. **Held:** the only secrets terra makes are infrastructure credentials, kept in OCI vaults and never in outputs.

**Precedence.** The ratified constitution (`.specify/memory/constitution.md`) overrides this guide. Each milestone was built through Spec Kit (`specs/001` to `specs/011`); the specs record the details and the decisions behind them. `docs/proofs/` holds the evidence from the real resources, and `docs/runbook.md` has one entry for every alarm and every manual procedure.

| terra owns | terra does not own (pons does) |
| --- | --- |
| OCI compartments, vaults, network, subnets, gateways, security groups, the break-glass bastion | Docker, Caddy, OS packages, users |
| Arm servers and their boot volumes; `cloudflared` installed once at first boot | Apps, Keycloak, Kill Bill, PostgreSQL software, `cloudflared` upgrades |
| The MySQL HeatWave DB system (main database) and its admin password | Databases and users inside MySQL; the small PostgreSQL for AI data |
| Cloudflare zone, DNS records and zone settings, Tunnels, Access apps and tokens, R2 buckets | Backup jobs that write to R2 |
| OCI budget, OCI alarms and notification topics, Cloudflare tunnel alerts, Better Stack monitors and heartbeats | Prometheus, Grafana, Loki, Alertmanager and their rules |
| The Terraform state stores, every CI and tool identity and their keys (bootstrap) | App secrets and environment variables |

&#91;embedded content: terra at a glance · repo, workflows, stacks, clouds, handover\]

GitHub Actions runs each stack: global holds the account-wide pieces, prod holds the always-on servers, uat comes and goes for tests, and dev is a coding server that is stopped unless someone is using it. pons then finds the servers by their tags and installs the software.

## Status (Dec 14, 2026)

| Milestone | Spec | State |
| --- | --- | --- |
| Bootstrap and the change pipeline | `specs/001-bootstrap-change-pipeline` | Applied; first run on the laptop on 2026-12-06, state moved into `terraform-state-bootstrap`, CI took over. Key rotation drill done (`terraform-ci-plan`). Proofs `0000-checks.md`, `0001-bootstrap-scope.md` |
| Global: budget, zone, records | `specs/002-global-budget-domains` | Applied. 20 USD budget with four alerts; zone `appliedintelligent.com` and its records adopted without changes; always-HTTPS and TLS 1.2 on. Weekly drift check. Proofs `0002-*` |
| Prod network | `specs/003-prod-network` | Applied. Proof `0003-prod-network.md` |
| Prod servers, tunnels, Access, alarms | `specs/004-prod-servers` | Applied. `app` and `workers` reachable over Access SSH; tunnel and alarm alerts proved. Proof `0004-prod-servers.md` |
| uat environment | `specs/005-uat-environment` | Applied; uat created and destroyed from the button. Proof `0005-uat-environment.md` |
| Prod MySQL | `specs/006-prod-mysql` | Applied. Prod servers connect, uat cannot. Proof `0006-prod-mysql.md` |
| Prod media storage | `specs/007-prod-media-storage` | Applied. `scripts/media-proof.sh` 34/34. Proof `0007-prod-media-storage.md`; day-32 cleanup check still to do |
| R2 backups | `specs/008-r2-backups-pages` (PR 2a) | Applied 2026-12-11 (`ai-backups-prod`, `ai-backups-staging`). `scripts/backup-proof.sh` and the day-8/day-31 expiry checks still to do |
| Pages sites | `specs/008-r2-backups-pages` (PR 2b) | **Not built.** Waits until the owner settles the site and blog domains; kept on the local branch `008-global-sites-wip` |
| Monitoring heartbeat | `specs/009-monitoring-heartbeat` | Applied, **paused**. Switched on by PR 3 (`monitoring_heartbeat_enabled = true`) once pons's Alertmanager sends signals. Proof `0009-monitoring-heartbeat.md` |
| dev server | `specs/010-dev-server` | Applied 2026-12-11; start/stop cycle proved. Browser checks of T3 Code and VS Code, and the "dev cannot reach prod" check, wait for pons's `dev` role. Proof `0010-dev-server.md` |
| Separate pons credentials | `specs/011-split-pons-credentials` | Identities applied and proved 2026-12-14 (#74). New uat and dev servers take the login key `pons-ci-uat-dev` (#75). The running dev server's key was swapped and the private keys moved to pons's GitHub environments on 2026-12-14. Proof `0011-split-pons-credentials.md` |
| Alert mail | `specs/012-alert-mail` | Applied 2026-12-14 (#80 to #83). Sender `monitoring@alerts.appliedintelligent.com`, its SPF, DKIM and DMARC records, six alarms and the credential `pons-alert-mail-smtp`. Three test alerts sent from `app` and accepted by the owner's provider. Inbox and header checks, the alarm triggers and one rotation still to do. Proof `0012-alert-mail.md` |
| Backup heartbeats | `specs/013-backup-heartbeats` | Applied 2026-12-15 (#85, #86). Six Better Stack heartbeats for pons's backup jobs (four nightly database dumps, the weekly settings export, the monthly restore drill), all **paused**, each switched on by its own key in `backup_heartbeats_enabled` once its job signals. Addresses only in the prod vault (`pons-betterstack-*`); 7 of 10 free heartbeats. Better Stack accepted the 31-day drill period. Proof `0013-backup-heartbeats.md` |
| Product addresses | `specs/016-product-addresses` | Applied 2026-12-16 (#101 global, #102 prod). One entry per product in `stacks/products.yaml` (first: `lumen`) gives Pages projects `<p>`/`<p>-staging` at their addresses, `<p>-api`/`<p>-api-staging` on the `app` tunnel and a paused monitor of `<p>-api`. Proofs `0016-product-addresses.md`: web app test pages, the trial draft PR and the switch-on still to do |
| Workers disk to 50 GB | PR #63 | Applied 2026-12-11 by replacing `workers` (new private IP 10.10.2.148) |

**What is left, all owner steps or pons work:**

- pons: create the MySQL databases and users, install `mysqld_exporter`, the admin rotation playbook, the apps' S3 settings per Compose project, backup jobs with unique names that signal their outside checks only on success (`docs/pons/backup-heartbeats.md`), Alertmanager's watchdog route to the heartbeat, Alertmanager's mail through `pons-alert-mail-smtp` (`docs/pons/alert-mail.md`) and the `dev` role (T3 Code on 3773, code-server on 8080; contract in `docs/pons/dev-role.md`). Never put a git credential that can push on dev (`docs/pons/credentials.md`).
- terra after pons: switch the heartbeat on (spec 009 PR 3); switch on each backup check as its job signals (spec 013); switch on each site monitor by its key in `site_monitors_enabled` once its address serves (spec 014; `auth` after pons brief 6 serves Keycloak; `lumen-api` once fabrica's API serves `/health`, spec 016).
- Proofs still open: R2 backup proof and expiry checks, media day-32 cleanup, the dev browser and isolation checks, pons's first inventory run with each of its identities.
- Pages (spec 008 PR 2b) once the site and blog domains are decided.

## Accounts and prerequisites

**Accounts**

1. **OCI tenancy, home region `eu-frankfurt-1`, upgraded to Pay As You Go.** Always Free compute and the free MySQL only exist in the home region, and it cannot be changed.
2. **Cloudflare account** holding the zone `appliedintelligent.com`. The domain is registered at **Spaceship**, not Cloudflare Registrar, so only DNS is on Cloudflare and terra does not check its registration settings (exception E3, spec 002). Zero Trust (Access) and R2 had to be enabled in the dashboard once before the first applies that used them.
3. **Better Stack account**, free plan, for outside uptime monitors, the Alertmanager heartbeat and the backup heartbeats (10 heartbeats free; 7 used).
4. **GitHub organisation** holding the `terra`, `pons` and `fabrica` repositories. On the free plan private repositories have no required reviewers, so the approval is the owner starting `apply.yml` by hand (constitution, active exception "approval by dispatch").

**Credentials**

Bootstrap creates every OCI identity and its API key; only the owner's own console user and the Cloudflare token-creator token are made by hand.

| Identity | Used by | Rights | Kept in |
| --- | --- | --- | --- |
| `terraform-ci` (everyday) | `apply.yml` for global, prod, dev | Writes in the `ai` tree and the stacks state store | GitHub environment `everyday-apply` |
| `terraform-ci-plan` | `plan.yml`, `drift.yml` | Read only | GitHub environment `everyday-plan` |
| `terraform-identity` / `terraform-identity-plan` | bootstrap apply / plan | Identities, policies, keys | GitHub environments `identity-apply` / `identity-plan` |
| `terraform-uat` | `uat.yml`, `uat-reaper.yml` | Only `ai/uat`, the uat state store, the uat secrets and topic | GitHub environment `uat` |
| `dev-operator` | `dev.yml` | Start/stop the dev server, manage the dev alarms (except moving them) to silence `dev-dev-down` | GitHub environment `dev-operator` (plus variable `DEV_COMPARTMENT_ID`) |
| `pons` | pons, production (staging included) | Reads its `pons-*` secrets in the prod vault and the prod inventory; nothing in uat or dev | pons's GitHub environments `staging`, `prod`, `shared` |
| `pons-uat-dev` | pons, uat and dev | Reads the uat and dev inventory and `pons-access-ci` in each; nothing in prod | pons's GitHub environments `uat`, `dev` |

Each environment holds `OCI_PRIVATE_KEY`, `OCI_FINGERPRINT`, `OCI_USER_OCID`, `OCI_TENANCY_OCID`, `OCI_REGION` and `OCI_NAMESPACE`, plus the Cloudflare tokens it needs (`CLOUDFLARE_API_TOKEN` to write, `CLOUDFLARE_READ_TOKEN` to plan; both issued by bootstrap) and `BETTERUPTIME_API_TOKEN`. Public keys live in `bootstrap/keys/` (named by month, so rotation adds a file); server SSH public keys live in `stacks/<env>/keys/`: the owner's everywhere, `pons-ci` in prod, `pons-ci-uat-dev` in uat and dev. They apply only when a server is created.

Secrets made by terra or bootstrap are never outputs. They live in the environment's vault: the tunnel tokens (`server-<role>-tunnel-token`, read by the server itself), the CI Access token (`pons-access-ci`), the MySQL admin password (`pons-mysql-admin`), the media S3 keys (`pons-media-prod-s3`, `pons-media-staging-s3`), the R2 backup keys (`pons-r2-backup-prod`, `pons-r2-backup-staging`), the heartbeat addresses (`pons-betterstack-heartbeat` and the six backup ones, `pons-betterstack-backup-*`, `pons-betterstack-settings-export`, `pons-betterstack-restore-drill`) and the alert mail credential (`pons-alert-mail-smtp`).

**Local tools**

- Terraform 1.15.5 (pinned in `.terraform-version`; the native OCI backend needs at least 1.12).
- OCI CLI with `~/.oci/config` for your own user; `cloudflared` for Access SSH.
- `tflint`, `trivy`, `terraform-docs` and `pre-commit`.

## Repository layout

Three layers: `bootstrap` (first run from a laptop, then CI with approval), `stacks` (one Terraform root per environment, each with its own state) and `modules` (the pieces the stacks call). Stacks only call modules.

```
terra/
├── bootstrap/                 # compartments, vaults, 3 state stores, every identity, policy and key
│   └── keys/                  # API public keys of the eight CI and tool identities
├── stacks/
│   ├── global/                # budget, zone and records, R2 backups, the permanent uat tunnel/Access/topic
│   ├── prod/                  # network, servers, tunnels, Access, MySQL, media, heartbeats
│   ├── uat/                   # throwaway server built with prod's modules
│   └── dev/                   # T3 Code and VS Code (code-server) server, stopped by default
├── modules/
│   ├── access/  alert-topic/  budget/  ci-identity/  cloudflare-token/  compartment/
│   ├── dns/  domains/  heartbeat/  mysql/  mysql-identity/  network/  r2/  server/
│   ├── server-identity/  state-store/  storage/  storage-service-identity/  tunnel/
│   ├── uptime-monitor/  vault/
├── scripts/                   # CI helpers, proofs, dev power, uat age; scripts/tests/ for their tests
├── docs/                      # runbook.md, proofs/, github-settings.md, pons/ (dev-role.md, credentials.md)
├── specs/                     # one Spec Kit folder per milestone (001 to 011)
├── .github/workflows/         # checks, plan, apply, drift, uat, uat-reaper, dev, scope-proof, lock-providers
├── .terraform-version
├── .tflint.hcl
└── .pre-commit-config.yaml
```

Each stack has `backend.tf`, `providers.tf`, `versions.tf`, `main.tf`, `variables.tf`, `outputs.tf`, a `tests/` folder (`terraform test` with mocks, plan only) and a generated `README.md`. Prod's and dev's servers list sits in its own `servers.tf`. Each module has `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, tests and a `terraform-docs` README. `stacks/<env>/terraform.tfvars` files are not committed.

Why separate stacks instead of workspaces: prod, uat and dev have different shapes, each has its own state so a uat destroy can never touch production, and plans stay small.

## State and locking

State lives in OCI Object Storage using Terraform's native `oci` backend, which [writes a lock object next to the state file](https://developer.hashicorp.com/terraform/language/backend/oci) and needs [Terraform 1.12 or later](https://blogs.oracle.com/cloud-infrastructure/terraform-oci-state-locking-backend). State stays on OCI so terra never depends on Cloudflare for its own state.

Bootstrap made three private, versioned state stores in the `terraform` compartment:

| Store | Holds | Who may write |
| --- | --- | --- |
| `terraform-state` | `stacks/global`, `stacks/prod`, `stacks/dev` | `terraform-ci` |
| `terraform-state-bootstrap` | bootstrap | `terraform-identity` |
| `terraform-state-uat` | `stacks/uat` | `terraform-uat` |

**How bootstrap was done (2026-12-06/07):** a local-state apply from the owner's laptop created 95 resources; the state was moved into `terraform-state-bootstrap` with `terraform init -migrate-state`, a CI plan showed no changes, and the local copy was deleted. Later bootstrap changes go through `apply.yml` root `bootstrap` in the `identity-apply` environment. Concurrent plans were proved to wait for, or be refused by, the lock.

```hcl
terraform {
  backend "oci" {
    bucket = "terraform-state"
    key    = "stacks/prod/terraform.tfstate"   # stacks/<name>/terraform.tfstate
    # namespace, region and credentials come from -backend-config, never from the file
  }
}
```

**Reading another stack's outputs.** Other stacks read `global` with `terraform_remote_state`; nothing reads prod, uat or dev. uat reads no remote state at all.

## Providers and versions

| Provider | Pin | Used for |
| --- | --- | --- |
| `oracle/oci` | `~> 9.15` | Compartments, identities, vaults, network, servers, MySQL, buckets, alarms, budget |
| `cloudflare/cloudflare` (v5) | `~> 5.30` | Zone settings, DNS records, Tunnels, Access, R2, API tokens |
| `BetterStackHQ/better-uptime` | `~> 0.22` | Site monitors and the heartbeats |
| `hashicorp/random` | `~> 3.9` | The MySQL admin password, unique suffixes |
| `hashicorp/time` | `~> 0.14` | Yearly key rotation, the uat `created_at` tag |
| `hashicorp/http` | `~> 3.5` | Reading Cloudflare's API where v5 has no resource (domain checks) |

Cloudflare v5 is a [ground-up rewrite](https://developers.cloudflare.com/changelog/post/2025-02-03-terraform-v5-provider/); most online examples still use v4 names, so check the registry docs. Lock files carry hashes for `linux_arm64` and `linux_amd64`; `lock-providers.yml` regenerates them after a provider change.

## Stacks

| Stack | Creates | Changes how often | Applied by |
| --- | --- | --- | --- |
| **global** | OCI budget (20 USD) with four alert rules; the zone `appliedintelligent.com` with all its records adopted, always-HTTPS, minimum TLS 1.2; R2 stores `ai-backups-prod` and `ai-backups-staging`; the permanent uat tunnel, `ssh-uat` behind Access, the `uat-ci` token and the `uat-alerts` topic (`uat.tf`); each product's Pages projects `<p>` and `<p>-staging` with their addresses (`products.tf`, from `stacks/products.yaml`). Records owned by prod and dev are listed in `records_owned_elsewhere`, plus each product's API names | Rarely | `apply.yml`, root `global` |
| **prod** | VCN `prod` with app and data subnets, NAT and service gateways, emptied default security list, NSGs `internal`, `db-client`, `mysql`, closed bastion `prodbastion`; servers `app` and `workers`; one tunnel per server and its hostnames (apex, `staging`, `auth`, `auth-admin`, `grafana`, `ssh-app`, `ssh-workers`); Access policies `prod-people` and `prod-ci`; alarms, tunnel and token-expiry alerts; paused site monitors; MySQL (`MySQL.Free`); media buckets; the paused monitoring and backup heartbeats; the private image registry `fabrica/<app>` (`registry.tf`); each product's `<p>-api` and `<p>-api-staging` on the `app` tunnel and a paused `<p>-api` monitor (`products.tf`, from `stacks/products.yaml`) | When servers are added or resized | `apply.yml`, root `prod` |
| **uat** | VCN `uat` (10.20.0.0/16) with its own NAT gateway, one server `uat` (1 core, 6 GB, 50 GB) built with prod's modules. No Cloudflare provider, no remote state | Created and destroyed per test | `uat.yml` |
| **dev** | VCN `dev` (10.30.0.0/16) with its own NAT gateway, server `dev-dev` (1 core, 6 GB, 50 GB), its tunnel with `ssh-dev`, `code.appliedintelligent.com` (T3 Code) and `vscode.appliedintelligent.com` (code-server) behind Access, `dev-alerts` topic | Rarely. The server is stopped by default and its running state is never configuration | `apply.yml`, root `dev`; `dev.yml` starts and stops it |

Staging is not separate infrastructure: it is a second Compose project on the prod servers. terra only adds its hostname and its media and backup stores.

**The servers list.** `stacks/prod/servers.tf` is the one place to add, remove or resize a prod server; instances, NSG membership, tunnels, hostnames, Access apps, alarms and tags all derive from it:

```hcl
servers = {
  app = {
    ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app", db_client = true
    routes = {
      "@"       = { service = "http://localhost:80", access = "public" }
      "staging" = { service = "http://localhost:80", access = "public" }
    }
  }
  workers = {
    ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "data", db_client = true
    routes = { "grafana" = { service = "http://localhost:3000", access = "people" } }
  }
}
```

Every server also gets `ssh-<role>` (people and CI) without listing it.

## Modules

| Module | Used by | Creates |
| --- | --- | --- |
| **compartment**, **vault**, **state-store**, **alert-topic** | bootstrap | Compartments `ai`, `ai/prod`, `ai/uat`, `ai/dev`, `terraform`; one vault per environment; the three state stores with their alarms; bootstrap's alert topic |
| **ci-identity**, **cloudflare-token** | bootstrap | The eight CI and tool users, groups, policies and API keys; the scoped Cloudflare tokens (write, read-only, R2 backup keys) |
| **server-identity**, **mysql-identity**, **storage-service-identity** | bootstrap | Dynamic groups and policies: a server reads only its own `server-*` secret; MySQL joins prod's NSGs and manages its VNIC; Object Storage may run lifecycle rules in `ai/prod` |
| **budget** | global | Tenancy budget of 20 USD with alerts at 1 USD, 50%, 100% and a 100% forecast |
| **domains** | global | Reads registration settings from the Registrar API (v5 has no registrar resource) and fails on a mismatch; appliedintelligent.com is exempt (E3, Spaceship) |
| **dns** | global, prod, dev | Cloudflare DNS records |
| **r2** | global | Private R2 buckets with expiry, unfinished-upload rule, optional lock, `r2.dev` off |
| **network** | prod, uat, dev | VCN without internet gateway or peering, NAT and service gateways, private subnets, emptied default list, NSGs `internal`, `db-client`, `mysql`, a closed bastion |
| **server** | prod, uat, dev | One `VM.Standard.A1.Flex` Ubuntu 24.04 aarch64 instance, no public IP, legacy IMDS off, cloud-init that installs `cloudflared` with the token read from the vault; alarms `down`, `cpu`, `memory`; tags. Never sets `state` |
| **tunnel** | global, prod, dev | One Cloudflare Tunnel per server, its routes and proxied records, its token in the vault, tunnel-health and token-expiry notifications |
| **access** | global, prod, dev | Access applications and policies (people by email, CI by service token) and the CI service token, stored in the vault |
| **uptime-monitor** | prod | Better Stack monitors for public hostnames and product APIs (paused until each serves) |
| **products** | global, prod | No resources: checks `stacks/products.yaml` and derives each product's names (web app projects, API routes, the API monitor) |
| **pages** | global | Direct Upload Pages projects and their custom domains (no Git source); records are **dns**'s |
| **mysql** | prod | `MySQL.Free` DB system, 50 GB, at `.20` of the data subnet, `mysql` NSG only, deletion protection, final backup; generated admin password in the vault as `pons-mysql-admin`; 70% storage alarm |
| **storage** | prod | Private media buckets and lifecycle rules; one storage alarm for the compartment. No keys (those are bootstrap's) |
| **heartbeat** | prod | One Better Stack heartbeat (paused unless `enabled`) and the vault secret with its address; prod calls it once for monitoring and six times for backups |
| **alert-mail** | global | OCI Email Delivery: the sending subdomain, its DKIM key and one approved sender; returns the SPF, DKIM and DMARC records for **dns** |
| **mail-alarms** | prod | Six alarms on the mail service: volume at 80 a day (WARNING) and five for mail that does not arrive (CRITICAL) |
| **registry** | prod | Private Oracle Container Registry repositories `fabrica/<app>`, one per entry of the app list; never public. No tokens (those are bootstrap's) |

The **pages** module is built for the product web apps (spec 016); the company site and blogs (spec 008 PR 2b) still wait. The planned single **monitoring** module was split: alarms live in **server**, **mysql** and **storage**; Cloudflare notifications in **tunnel**; topics in **alert-topic**; outside checks in **uptime-monitor** and **heartbeat**.

**MySQL notes**

- Main database for apps, Keycloak and Kill Bill, prod and staging. Free systems are standalone, fixed shape `MySQL.Free`, 50 GB that cannot grow ([Oracle](https://docs.oracle.com/en-us/iaas/mysql-database/doc/creating-always-free-db-system.html)).
- `ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain]`. Never set `mysql_version` ([it forces recreation](https://blogs.oracle.com/mysql/?p=3384)); never change the admin password in Terraform (runbook `mysql-admin-rotate`). Maintenance `sun 05:00` UTC.
- Oracle refuses a backup policy on an Always Free system, so terra sets none (#42); pons dumps to R2 nightly.
- At 10.10.2.20 in the data subnet; reachable on 3306 only from `db-client` members (`app`, `workers`). Proved: both prod servers get MySQL's greeting, uat does not.
- terra creates only the admin password; pons creates every database and user.

**Storage notes**

- App files go to OCI Object Storage over the S3-compatible API, through the service gateway. Backups go to R2, another company.
- `ai-media-prod` is versioned, previous versions deleted after 30 days; `ai-media-staging` is unversioned; both abandon unfinished uploads after 7 days. Alarm `prod-media-storage` at 15 GiB.
- The S3 keys are bootstrap's, one per environment, each confined to its bucket; the prod key cannot delete previous versions.
- R2: `ai-backups-prod` expires after 30 days and is locked for 30 days (so backup names must be unique); `ai-backups-staging` expires after 7 days. Cloudflare has no R2 usage alert on this plan, so `drift.yml` checks usage against 8 GB (`scripts/r2-usage.sh`).

**Registry notes** (spec 015)

- One private repository per app, `fabrica/<app>` in `ai/prod`, from the `apps` list in `stacks/prod/registry.tf`. A push to an unlisted app is refused; Oracle's "create on first push" stays off.
- Two auth tokens from bootstrap: `registry-publish` (push and move labels, no delete; the owner copies it into fabrica) and `registry-fetch` (read only; `pons-registry-fetch`, read by pons). Rotation by the repository variables `REGISTRY_PUBLISH_TOKENS` / `REGISTRY_FETCH_TOKENS`, like alert mail.
- Oracle's retention policy is console-only and cannot keep the newest versions, so `registry-cleanup.yml` runs `scripts/registry-cleanup.sh` daily with the delete-only `registry-cleanup` identity: versions with a deploy label (`prod`, `prod-previous`, `staging`, `staging-previous`), the newest 5 of each app and anything younger than 30 days are kept. The same run warns through `prod-alerts` when registry plus media storage reaches 16 GiB (`scripts/registry-storage.sh`).
- Servers run versions by fingerprint; fabrica moves the deploy labels (`docs/fabrica/image-registry.md`, `docs/pons/image-registry.md`).

**Server notes**

- Instances ignore `source_details[0].source_id`, `metadata["user_data"]`, `metadata["ssh_authorized_keys"]` and `availability_domain`: a new image, boot script or key never replaces a server, and a server made by a capacity retry stays where it is.
- Boot volumes are 50 GB, OCI's minimum (47 GB was refused). Disks cannot shrink; making one smaller means replacing the server (runbook `server-replace`, done for `workers` in #63).
- First boot: the boot script reads the tunnel token with the instance's own identity into a root-only env file and starts `cloudflared`; package installs retry so a brief DNS failure cannot leave a server without its tunnel (#45). The script must not run from `/run` (mounted `noexec`; #30).
- `prevent_destroy` cannot read a variable: prod is protected by the `allow-destroy` label guard in `plan.yml` and the owner's dispatch of `apply.yml`.

## Networking and security

No server has a public IP and no rule anywhere accepts traffic from the internet. Web traffic reaches the servers through Cloudflare Tunnels that the servers open outward. Admin SSH, CI deploys, Grafana, T3 Code and VS Code go through the same tunnels, behind Cloudflare Access. Servers reach the internet only outward through a NAT gateway, and Oracle services through the service gateway. NAT gateways need Pay As You Go ([Oracle community](https://community.oracle.com/CustomerConnect/discussion/616587/allow-using-nat-service-gateways-instead-of-ephemeral-public-ips-in-always-free-tier)).

&#91;embedded content: prod and UAT networks · who can reach what\]

**Address plan**

| Network | CIDR | Holds |
| --- | --- | --- |
| prod VCN | 10.10.0.0/16 | NAT gateway, service gateway, `prodbastion` |
| prod app subnet | 10.10.1.0/24 | `app` |
| prod data subnet | 10.10.2.0/24 | `workers` (10.10.2.148), MySQL (10.10.2.20) |
| uat VCN / subnet | 10.20.0.0/16 / 10.20.1.0/24 | `uat-uat` while a test runs; its own NAT gateway |
| dev VCN / subnet | 10.30.0.0/16 / 10.30.1.0/24 | `dev-dev`; its own NAT gateway; no peering, no route to MySQL or prod |

**NAT gateways.** The limit reads `nat-gateway-count = 1` per region, but in practice it is one per VCN: uat got its own on 2026-12-08 and dev on 2026-12-11, with no limit increase (the console refused the increase request). The earlier "hub NAT" idea is impossible in OCI (spec 003 research R1).

**Network security groups**

| NSG | Inbound | From |
| --- | --- | --- |
| `internal` | All TCP | Servers in the same VCN; SSH only from the bastion's private address |
| `db-client` | (membership only) | Marks servers allowed to reach MySQL |
| `mysql` | TCP 3306 | `db-client` members only |
| default security list | Nothing | Emptied by terra |

**SSH and deploys.** `ssh-app`, `ssh-workers`, `ssh-dev` and `ssh-uat` are SSH routes in each server's tunnel behind Access. People log in with `cloudflared access ssh` and an email code; CI uses each environment's own service token (`prod-ci`, `uat-ci`, `dev-ci`), stored as `pons-access-ci` in that environment's vault. A request without a login is redirected to the Access login page, never to the origin (proved). Cloudflare Zero Trust is [free under 50 users](https://www.cloudflare.com/plans/sase-zero-trust.md).

**Break-glass access.** OCI Bastion is enabled with no sessions; its allow-list holds a documentation address until an incident, when the owner widens it to their own /32 by PR (runbook `bastion-break-glass`).

**Hardening done by terra:** `assign_public_ip = false` everywhere; no inbound internet rule (also enforced by repo trivy checks); `are_legacy_imds_endpoints_disabled = true`; Oracle-managed encryption on boot volumes; separate compartments for prod, uat and dev; each server can read only its own tunnel token.

## Capacity rules

| Limit | Value | Source |
| --- | --- | --- |
| Arm cores across all A1 servers | 4 free (owner's ruling 2026-12-08); prod's guard `free_ocpus` stays at 2 | OCI Always Free |
| Arm memory | 24 GB free; prod's guard `free_memory_gb` stays at 12 | OCI Always Free |
| Block storage | 200 GB (`free_storage_gb`) | OCI Always Free |
| MySQL HeatWave | 1 free system, 50 GB fixed | OCI Always Free |
| Object Storage | 20 GB (media plus state) | OCI Always Free |

| Server | Size | Boot volume | Cost |
| --- | --- | --- | --- |
| `app` | 1 core, 6 GB | 50 GB | free |
| `workers` | 1 core, 6 GB | 50 GB | free |
| `dev` (stopped by default) | 1 core, 6 GB | 50 GB | free |
| `uat` (temporary) | 1 core, 6 GB | 50 GB | free |
| MySQL | `MySQL.Free` | 50 GB | free |
| **Total** | 4 cores, 24 GB | 200 GB | **0 USD** |

All four servers together fill the free allowance exactly, so uat and dev cost nothing. Any growth now costs money: no server disk above 50 GB without the owner reopening that decision.

**Enforced in code.** Prod's `servers` variable has `validation` blocks (not a `check`, which only warns) that fail the plan when totals exceed `free_ocpus`, `free_memory_gb` or `free_storage_gb`, or a server is not a whole 1 to 4 cores, at least 50 GB, and so on. Each stack sees only its own servers, so the tenancy budget (alert at any spend over 1 USD) is the real guard.

**Out of capacity.** For prod (and dev), `apply.yml` runs `scripts/capacity-retry.sh`: up to 3 attempts, 10 minutes apart, only on "Out of host capacity", each re-planning in the next availability domain and applying only inside the reviewed counts (runbook `capacity-retry`).

## Handover to pons

pons finds servers by tags, not by reading terra's state.

| Tag | Values |
| --- | --- |
| `env` | `prod`, `uat`, `dev` |
| `role` | `app`, `workers`, `uat`, `dev` |
| `stack` | `global`, `prod`, `uat`, `dev` |
| `managed_by` | `terra` |

pons uses the `oracle.oci.oci` dynamic inventory filtered on `managed_by == "terra"` and grouped by `env` and `role`.

**Outputs**

| Output | Stack | Consumed by |
| --- | --- | --- |
| `server_private_ips`, `server_ids`, `hostnames` | prod | pons group vars |
| `tunnel_token_secret_ids` | prod, dev | the server itself at first boot; pons after a rotation |
| `access_ci_client_id`, `access_ci_secret_id` | prod | pons reads the CI Access token (`pons-access-ci`) |
| `mysql_endpoint`, `mysql_admin_secret_id`, `mysql_id` | prod | pons: apps, Keycloak, Kill Bill, `mysqld_exporter`; admin password from `pons-mysql-admin` |
| `media_buckets`, `media_s3_endpoint`, `object_storage_namespace` | prod | pons app config; keys from `pons-media-prod-s3`, `pons-media-staging-s3` |
| `monitoring_heartbeat_secret_id` | prod | pons points Alertmanager's watchdog at `pons-betterstack-heartbeat` |
| `backup_heartbeat_secret_ids` | prod | pons gives each backup job its own address, by key (`docs/pons/backup-heartbeats.md`) |
| `registry_host`, `registry_repositories`, `registry_fetch_secret_id` | prod | pons logs production servers in with `pons-registry-fetch` and runs images by fingerprint (`docs/pons/image-registry.md`) |
| `r2_buckets`, `r2_endpoint` | global | pons backup jobs; keys from `pons-r2-backup-prod`, `pons-r2-backup-staging` |
| `product_apis` | prod | pons's Caddy dispatches each product's API names (`docs/pons/product-addresses.md`) |
| `web_apps` | global | fabrica deploys each product's web app (`docs/fabrica/product-addresses.md`) |
| `ssh_hostnames`, `code_hostname`, `vscode_hostname`, `inventory_tags` | dev | pons `dev` role |
| `ssh_hostname`, `private_ips`, `tags`, `access_secret_id`, `commit` | uat | written to the `uat.yml` run summary as the handover |

No output carries a credential; `scripts/tests/heartbeat-address.test.sh` fails if one does. Changing an output pons depends on needs a linked pons change.

## Monitoring

Prometheus, Grafana, Loki, Alertmanager and Alloy run on `workers`, installed by pons. terra's part:

| Piece | What it is | State |
| --- | --- | --- |
| Server alarms | `<env>-<role>-down` (CRITICAL), `-cpu`, `-memory` (WARNING) per server, to `prod-alerts`, `uat-alerts` or `dev-alerts` | Live; prod down alarm proved by stopping `workers` |
| MySQL storage | Alarm at 70% | Live |
| Media storage | `prod-media-storage` at 15 GiB | Live |
| State stores | Growth alarms from bootstrap | Live |
| Budget | 1 USD, 50%, 100%, forecast | Live |
| Cloudflare | Tunnel health and Access token expiry notifications | Live; tunnel-down email proved |
| R2 usage | Weekly check against 8 GB in `drift.yml` | Live |
| Better Stack site monitors | Apex and staging (success status); `auth` (`"UP"` on `/health/ready`, runbook `sign-in-down`, spec 014); each product's production API (`"status":"ok"` on `/health`, runbook `api-down`, spec 016; staging and web apps unmonitored, constitution X exception). Free plan 10: 4 used, 3 reserved for the company site and blogs | Created **paused**; each switched on by its key in `site_monitors_enabled` once its address serves |
| Better Stack heartbeat | Alertmanager signals every 60 s, alert after 5 minutes of silence | Created **paused**; switched on by spec 009 PR 3 |
| Better Stack backup heartbeats | Four nightly dumps (alert after 30 h), settings export (8 days), restore drill (33 days); CRITICAL for prod data, WARNING otherwise; runbook `backup-silent` | Created **paused**; each switched on by its key in `backup_heartbeats_enabled` (spec 013) |
| Alert mail | Email Delivery sender for Alertmanager; `prod-alert-mail-volume` (WARNING at 80 a day, 3,000 a month free) and five CRITICAL `prod-alert-mail-*` alarms for bounced, blocked, dropped or spam-marked mail, all to `prod-alerts` | Live (spec 012); the counters match the mail sent |

Every alarm names its severity and its `docs/runbook.md` entry in the message body.

**dev alarms.** When `dev.yml` stops the dev server, it adds one suppression (about 89 days) on `dev-dev-down`, so a stopped dev does not page anyone; on start it removes it after a 10-minute grace.

## CI/CD

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `checks.yml` | Every push and PR | `fmt`, `validate`, `tflint`, `trivy`, `terraform-docs`, `terraform test` on every root and module, script tests; job `uat-required` keeps a server-level PR red until its commit is `uat-tested` |
| `plan.yml` | PR (also on label changes) | Detects changed roots (`scripts/changed-roots.sh`), plans each with the read-only credential, posts the plan with import/add/change/destroy counts as a comment; fails a plan that destroys or replaces in prod, or an R2 store, Pages project or Pages domain in global, unless the PR has the `allow-destroy` label |
| `apply.yml` | Manual, from `main`; inputs `root` (bootstrap, global, prod, dev), `reviewed_plan`, optional `replace` | Re-plans and applies only if the counts match exactly what the owner typed. Starting it is the approval (no reviewers on the free plan). Bootstrap applies in `identity-apply`, the rest in `everyday-apply`. Capacity retry for prod; stops a newly created dev server after its first boot |
| `drift.yml` | Mondays 03:17 UTC | Plans global, prod and dev; a non-empty plan opens an issue; checks R2 usage |
| `uat.yml` | Manual, from any branch; `create` or `destroy` | Applies `stacks/uat` from that branch with the `terraform-uat` credential; writes the pons handover; sets the commit status `uat-tested` |
| `uat-reaper.yml` | Hourly at :17 | Destroys uat when any VCN or instance in `ai/uat` is over 3 hours old by OCI's creation time; succeeds quietly when there is no uat (#71) |
| `dev.yml` | Manual `start`/`stop`; nightly 22:00 UTC stop | Runs `scripts/dev-power.sh` with the `dev-operator` credential |
| `scope-proof.yml` | Manual | Proves each identity can do what it should and nothing more |
| `lock-providers.yml` | Manual | Regenerates provider lock files for both platforms |

**Infra change flow**

1. Open a PR; `checks` and `plan` run.
2. Server-level change (network, firewall, image, cloud-init, server module)? Run `uat.yml create` from the branch; pons runs its playbook and smoke checks on uat; run `destroy` (or let the reaper do it).
3. Merge.
4. Start `apply.yml` with the root and the counts from the PR's plan.
5. Record the result in `docs/proofs/` when the spec asks for it.

Workflow details: `concurrency: tfstate-<root>`; credentials written to temp files and deleted at the end; actions pinned by commit; `-lock-timeout=5m`; never `-auto-approve` on a laptop, `-lock=false` or `-target`.

## Conventions

| Thing | Pattern | Example |
| --- | --- | --- |
| Instances | `<env>-<role>` | `prod-app`, `prod-workers`, `uat-uat`, `dev-dev` |
| Network pieces | `<env>-<kind>`; bastion `<env>bastion` | `prod-vcn`, `prod-app`, `prodbastion` |
| Alarms | `<env>-<role>-<signal>` | `prod-workers-down` |
| Vault secrets | `server-<role>-tunnel-token`, `pons-<what>` | `pons-mysql-admin` |
| Buckets | `ai-<purpose>-<env>` | `ai-media-prod`, `ai-backups-staging` |
| Hostnames | `<label>.appliedintelligent.com` | `ssh-app`, `grafana`, `code`, `vscode` |
| Variables | snake_case, units in the name | `memory_gb`, `boot_gb` |

- Every variable has a type and description, with `validation` where a mistake is costly. No hard-coded OCIDs.
- Modules never configure providers.
- **Never use `terraform state` subcommands** (constitution): refactor with `moved`, adopt with `import`, drop with `removed` blocks.
- Every new resource ships with its alerting and a runbook entry in the same change. Any change that can add spend states its monthly cost in the spec and PR.
- PR titles say what changes in the real world and the spend: "Add the dev server (1 OCPU, 6 GB), stopped by default (no spend)". One stack per PR where possible.

## Build order

Every milestone is built. Ticks mean the code is merged and applied.

- [x] **1. Accounts.** OCI tenancy in `eu-frankfurt-1` on Pay As You Go; Cloudflare zone active; repo with `.terraform-version`, pre-commit and `.tflint.hcl`. Checks catch planted defects (proof 0000).
- [x] **2. Bootstrap.** Compartments, vaults, three state stores, seven identities (eight since spec 011); laptop run, state moved, CI with approval; `checks`, `plan`, `apply`, `scope-proof` (spec 001).
- [x] **3. Global stack.** Budget, zone and records adopted, always-HTTPS and TLS 1.2, weekly drift (spec 002).
- [x] **4. Prod network** (spec 003).
- [x] **5. Prod servers.** `app` and `workers`, tunnels, Access, alarms, capacity retry; SSH through Access proved (spec 004).
- [x] **6. uat stack and workflows** (spec 005).
- [x] **7. Database pieces.** MySQL (spec 006) and media buckets (spec 007); `media-proof.sh` passes.
- [~] **8. Cloudflare extras.** R2 backup stores applied (spec 008 PR 2a); `backup-proof.sh` still to run. Pages waits for the domain decision (PR 2b).
- [~] **8b. Monitoring heartbeat.** Applied paused (spec 009); switched on when pons sends signals.
- [~] **8d. Backup heartbeats.** Applied paused (spec 013); each switched on when its pons job signals.
- [~] **8c. Alert mail.** Applied (spec 012); a test from `app` passed. Owner checks still to do; pons sends Alertmanager's mail through it.
- [x] **9. Dev stack.** Applied, stopped by default, start/stop proved (spec 010); browser checks wait for pons's `dev` role.
- [ ] **10. Image registry.** In code (spec 015): bootstrap tokens and identities, `fabrica/pons-test`, the daily clean-up. Applies and proofs are owner steps.
- [~] **11. Dev runs fabrica's checks.** Contract written (spec 018, documents only), needed by pons brief 10: a CI runner for fabrica on dev, its own user and memory ceiling, walled off from the editors and the server's cloud identity, no credential that can push or publish. fabrica must be private before the runner is registered.
- [~] **12. Sites on any domain.** In code (spec 017): one entry per domain in `stacks/domains.yaml`, a wildcard route per domain to `app`'s tunnel, and the registry repository `fabrica/sites`, needed by pons brief 9. Static sites on Pages (the rest of brief 18) are made by fabrica's workflow `hosted-sites`, started by pons (pons spec 009); terra manages none of those projects (constitution I exception).
- [ ] **13. Customer mail sender.** Draft (brief 19): sending addresses for product mail and newsletters, apart from each other and from alerts. Needed by fabrica brief 1 and pons brief 18.
- [ ] **14. Company tool addresses.** Draft (brief 20): one address per internal tool behind Access, added as each tool is built. Needed by pons briefs 15 and 17 to 19, and fabrica brief 2.

## Risks and open questions

| Risk | Effect | What we do |
| --- | --- | --- |
| Oracle changes the free allowance | Servers cost money | Budget alert from 1 USD; prod's guard still assumes 2 cores and 12 GB |
| No Arm capacity in the region | New servers or uat fail to create | Keep prod servers; resize in place; capacity retry across availability domains |
| A plan destroys a prod server | Data loss | `allow-destroy` guard, reviewed counts on apply, nightly backups to R2 |
| State store deleted or corrupted | terra cannot plan | Versioning; only CI identities and the owner can write; runbook `state-restore` |
| MySQL auto-upgrade breaks an app | Login, billing or an app down | Sunday maintenance window; nightly R2 dumps (runbook `mysql-maintenance`) |
| The free MySQL's 50 GB fills | Writes fail | Alarm at 70%; move to a paid shape before it fills |
| The free 200 GB block storage is full | Any new disk costs money | All four servers at 50 GB; growth needs the owner's decision |
| A forgotten uat or a running dev | Uses the allowance | Reaper after 3 hours; nightly dev stop |

**Settled since the first draft**

- Home region: `eu-frankfurt-1`.
- 4 cores and 24 GB is treated as free (owner's ruling 2026-12-08); uat and dev cost 0 USD.
- One NAT gateway per VCN works; no limit increase needed.
- R2 is managed by terra. The domain stays at Spaceship.
- Approval is the owner's dispatch of `apply.yml`, because the free GitHub plan has no reviewers.

**Still open**

- The site and blog domains, which unblock Pages (spec 008 PR 2b) and the site monitors.
- When the free MySQL fills: a paid shape, or move staging's databases off it first?
- Whether to use the Cloudflare WARP client instead of per-host SSH hostnames.

## Sources

- [Terraform: oci backend](https://developer.hashicorp.com/terraform/language/backend/oci)
- [Oracle blog: native OCI backend for Terraform with state locking](https://blogs.oracle.com/cloud-infrastructure/terraform-oci-state-locking-backend)
- [Oracle: Using Object Storage for state files](https://docs.oracle.com/en-us/iaas/Content/dev/terraform/object-storage-state.htm)
- [Oracle: Always Free resources](https://docs.oracle.com/en-us/iaas/Content/FreeTier/resourceref.htm)
- [Cloudflare: Terraform v5 provider is generally available](https://developers.cloudflare.com/changelog/post/2025-02-03-terraform-v5-provider/)
- [Cloudflare: Terraform changelog](https://developers.cloudflare.com/changelog/product/terraform/)
- [Cloudflare: R2 pricing](https://developers.cloudflare.com/r2/pricing)
- [Cloudflare: Pages limits](https://developers.cloudflare.com/pages/platform/limits)
- [Oracle: Creating an Always Free MySQL DB system](https://docs.oracle.com/en-us/iaas/mysql-database/doc/creating-always-free-db-system.html)
- [Oracle: Increasing the storage of a DB system](https://docs.oracle.com/iaas/mysql-database/doc/increasing-storage-db-system.html)
- [Oracle: Editing a DB system (changing shape)](https://docs.oracle.com/iaas/mysql-database/doc/editing-db-system.html)
- [Oracle MySQL blog: HeatWave upgrades and Terraform](https://blogs.oracle.com/mysql/?p=3384)
