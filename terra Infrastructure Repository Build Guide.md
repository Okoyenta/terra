# terra: Infrastructure Repository Build Guide

Dec 4, 2026 · @Evaristus Okoyenta

## Summary

terra is the Terraform repository that creates everything we rent from Oracle Cloud (OCI) and Cloudflare: servers, networks, firewalls, the managed MySQL, DNS, OCI media buckets, R2 backup buckets, Pages projects and budget alerts. It stops at the operating system boundary. Once a server exists and is reachable, pons takes over and installs software on it.

The goals for the first version:

- Production runs on up to four Arm servers inside the OCI Always Free allowance, sized by variables.
- The infra UAT server can be created and destroyed from a GitHub Actions button.
- Every change goes through a pull request with a plan, and production applies need an approval.
- Nothing in terra holds an app secret or app configuration.

| terra owns | terra does not own (pons does) |
| --- | --- |
| OCI compartments, network, subnets, gateways, security rules | Docker, Caddy, OS packages, users |
| Arm servers and their boot volumes | Apps, Keycloak, Kill Bill, PostgreSQL software |
| The MySQL HeatWave DB system (main database) and its admin user | Databases and users inside MySQL; the small PostgreSQL for AI data |
| Cloudflare domain registrations, zones, DNS records, Tunnel, R2 buckets, Pages projects | Backup jobs that write to R2 |
| OCI budget and alert rule | Monitoring and uptime checks |
| The Terraform state stores (created by bootstrap) | App secrets and environment variables |

&#91;embedded content: terra at a glance · repo, workflows, stacks, clouds, handover\]

GitHub Actions runs each stack: global sets up the accounts once, prod holds the always-on servers, and uat comes and goes for tests. pons then finds the servers by their tags and installs the software.

## Accounts and prerequisites

You need four accounts and a handful of local tools before the first `terraform init`.

**Accounts**

1. **OCI tenancy, upgraded to Pay As You Go.** Pick the home region carefully: Always Free compute and the free MySQL only exist there, and it cannot be changed later. Choose a region close to your users with a good Arm capacity record.
2. **Cloudflare account** managing all our domains: each one registered at, or transferred to, Cloudflare Registrar, so registration, renewal and DNS live in one place. Buying or transferring a domain is done once in the dashboard; terra then manages each domain's settings (auto-renew, transfer lock, WHOIS privacy) and its zone.
3. **GitHub organisation** holding the `terra`, `pons` and `fabrica` repositories.
4. **A password manager** for the OCI API key, Cloudflare token and MySQL admin password.

**Credentials terra needs**

| Credential | Where it is made | Scope | Stored in |
| --- | --- | --- | --- |
| OCI API signing key (user `terraform-ci`) | OCI console, Identity, a dedicated user in group `terraform` | Policy limited to the `ai` compartment tree plus the state bucket | GitHub secrets `OCI_PRIVATE_KEY`, `OCI_FINGERPRINT`, `OCI_USER_OCID`, `OCI_TENANCY_OCID` |
| Cloudflare API token | Cloudflare, My Profile, API Tokens | Zone DNS edit and Zone Settings edit for all our zones; account Registrar, R2, Pages, Cloudflare Tunnel, and Access apps, policies and service tokens edit | GitHub secret `CLOUDFLARE_API_TOKEN` |
| Cloudflare Access service token (CI) | Created by terra | Lets GitHub Actions pass Cloudflare Access to the SSH hostnames; rotate yearly | Sensitive terra output, copied to pons's GitHub secrets |
| SSH public key | Your laptop (`ssh-keygen -t ed25519`) | Initial login to servers; pons replaces it with its own users | Repository variable `TF_VAR_ssh_public_key` |
| MySQL admin password | Generated once in the password manager | Admin user of the MySQL DB system | GitHub Environment secret TF\_VAR\_mysql\_admin\_password |

Use a separate OCI user for CI rather than your own console user, so its key can be rotated or revoked without locking you out.

**Local tools**

- Terraform 1.12 or later (the OCI native state backend needs 1.12). Pin the exact version in `.terraform-version`.
- OCI CLI, configured with `~/.oci/config` for your own user.
- `tflint`, `trivy` and `terraform-docs` for checks (see Conventions).
- `pre-commit` to run formatting and checks before each commit.

## Repository layout

The repo has three layers: `bootstrap` (first run from a laptop, then CI with approval), `stacks` (one Terraform root per environment, each with its own state), and `modules` (reusable pieces the stacks call).

```
terra/
├── bootstrap/                 # compartments, vaults, 3 state stores, every identity, policy and key
│   ├── main.tf
│   └── README.md
├── stacks/
│   ├── global/                # budget, Cloudflare zone settings, R2, Pages
│   │   ├── backend.tf
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── terraform.tfvars
│   ├── prod/                  # VCN, prod servers, MySQL, Tunnel, prod DNS records
│   │   └── (same files)
│   └── uat/                   # throwaway server for infra tests
│   └── dev/                   # T3 Code server
│       └── (same files)
├── modules/
│   ├── network/
│   ├── server/
│   ├── tunnel/
│   ├── dns/
│   ├── r2/
│   ├── pages/
│   └── budget/
├── .github/workflows/
│   ├── plan.yml
│   ├── apply.yml
│   ├── uat.yml
│   └── uat-reaper.yml
├── .terraform-version
├── .tflint.hcl
├── .pre-commit-config.yaml
└── README.md
```

Why separate stacks instead of Terraform workspaces: prod and UAT have different shapes (UAT is one server and no Pages; its tunnel is permanent, in global), each gets its own state file so a UAT destroy can never touch production, and plans stay small and fast.

Each module folder holds `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` and a generated `README.md`.

## State and locking

State lives in an OCI Object Storage bucket using Terraform's native `oci` backend, which locks state without a separate database. The backend [writes a lock object next to the state file](https://developer.hashicorp.com/terraform/language/backend/oci) using Object Storage's conditional-write header, and it is [supported from Terraform 1.12](https://blogs.oracle.com/cloud-infrastructure/terraform-oci-state-locking-backend). The older S3-compatible route is now marked deprecated by Oracle and has no locking.

State files are a few kilobytes, so they fit easily inside OCI's 20 GB free Object Storage. Backups stay on Cloudflare R2; state stays on OCI so terra never depends on the thing it manages for its own state.

**Bootstrap (once, from your laptop)**

1. In `bootstrap/`, with local state, create: the `ai`, `ai/prod`, `ai/uat`, `ai/dev` and `terraform` compartments, one vault per environment, three private versioned state stores in `terraform` (`terraform-state` for global/prod/dev, `terraform-state-bootstrap`, `terraform-state-uat`), and every identity, policy and key. See `bootstrap/README.md` and spec 001.
2. Run `terraform apply` locally once, then move the state into `terraform-state-bootstrap` (`terraform init -migrate-state`) and delete the local copy after a zero-change CI plan. Later bootstrap changes go through CI with approval in `identity-apply`; the state is not kept in a password manager.
3. Upload the CI user's API public key in the console and copy the fingerprint into GitHub secrets.

Turn on bucket versioning: the backend docs strongly recommend it for recovering from accidental deletes.

**Backend block (each stack)**

```hcl
terraform {
  backend "oci" {
    bucket    = "terraform-state"
    namespace = "<object storage namespace>"
    key       = "stacks/prod/terraform.tfstate"   # global / prod / uat
    region    = "<home region>"
  }
}
```

Credentials are passed as a partial configuration (environment variables or `-backend-config`), never written in the file.

**Reading another stack's outputs.** `prod` and `uat` read the zone ids and domain names from `global` (compartment ids come from bootstrap) with a `terraform_remote_state` data source pointing at `stacks/global/terraform.tfstate`. Keep cross-stack reads to that one direction: global feeds the others, never the reverse.

## Providers and versions

Use four providers, pinned to a minor version, with the lock file committed.

| Provider | Source | Used for |
| --- | --- | --- |
| OCI | `oracle/oci` | Compartments, network, servers, budgets, state bucket |
| Cloudflare | `cloudflare/cloudflare` (v5) | DNS records, zone settings, R2 buckets, Pages projects |
| Time | `hashicorp/time` | Yearly rotation of keys and tokens issued by bootstrap |
| Random | `hashicorp/random` | Suffixes for unique names (UAT server, buckets) |

Cloudflare's v5 provider is a [ground-up rewrite generated from their API schemas](https://developers.cloudflare.com/changelog/post/2025-02-03-terraform-v5-provider/), and Cloudflare now [calls v5 stable and recommends it](https://developers.cloudflare.com/changelog/product/terraform/). Start on v5 directly; most online examples still use v4 resource names, so check the registry docs rather than copying old snippets.

```hcl
terraform {
  required_version = "~> 1.12"
  required_providers {
    oci        = { source = "oracle/oci",            version = "~> 7.0" }
    cloudflare = { source = "cloudflare/cloudflare", version = "~> 5.0" }
    random     = { source = "hashicorp/random",      version = "~> 3.6" }
  }
}
```

Pin to the newest minor at the time you start (replace `~> 7.0` and `~> 5.0` with what `terraform init` resolves), commit `.terraform.lock.hcl`, and run `terraform init -upgrade` in a dedicated PR once a month. Generate lock hashes for both `linux_arm64` and `linux_amd64` (`terraform providers lock -platform=...`) so CI and your laptop agree.

## Stacks

Four stacks, applied in order: `global` first, then `prod`, and `uat` only when an infra change needs testing; dev is independent and can come any time.

| Stack | Creates | Changes how often | Applied by |
| --- | --- | --- | --- |
| **global** | OCI budget with four alert rules; Cloudflare zones and records for every domain, plus zone settings (always HTTPS, minimum TLS 1.2); registration settings verified, not written; R2 buckets `ai-backups-prod` and `ai-backups-staging`; Pages projects for the company site and blogs | Rarely | CI after approval |
| **prod** | VCN `prod`, private app and data subnets, NAT and service gateways, security rules; servers `app` and `workers`; MySQL HeatWave DB system (main database); OCI Object Storage buckets ai-media-prod and ai-media-staging; Cloudflare Tunnel with routes and DNS records for `appliedintelligent.com`, `staging.appliedintelligent.com` and app subdomains | When servers are added or resized | CI after approval |
| **uat** | VCN `uat` (separate from prod), one private subnet with its own NAT gateway (tenancy NAT limit 3), one A1 server built with prod's modules. The uat tunnel, `ssh-uat` behind Access, its tokens and the `uat-alerts` topic are permanent and live in `stacks/global/uat.tf` (spec 005) | Created and destroyed per test | The UAT workflow |
| **dev** | VCN dev (10.30.0.0/16, separate from prod, no route to the prod databases), one private subnet with a NAT gateway, one A1 server (1 core, 6 GB, 47 GB) for T3 Code and coding agents, its tunnel, and Access apps for ssh-dev and code.appliedintelligent.com | Rarely; the server can be stopped when idle | CI after approval |

Why staging is in `prod`: staging is not separate infrastructure, it is a second Compose project on the prod servers. terra only adds its DNS record; everything else about staging belongs to pons.

Why UAT gets its own VCN: a throwaway server should never sit in the same network as the production database. A separate VCN also lets you test network and firewall changes without touching prod.

**Example `stacks/prod/terraform.tfvars`**

```hcl
region       = "<home region>"
vcn_cidr     = "10.10.0.0/16"

servers = {
  app = { ocpus = 1, memory_gb = 6,  boot_gb = 50 , subnet = "app"   ,  role = "app" }
  # no db server: MySQL is managed, PostgreSQL for AI runs on workers
  workers = { ocpus = 1, memory_gb = 6, boot_gb = 100, subnet = "data"   , role = "workers" }
}

mysql_enabled = true   # free managed MySQL: apps, Keycloak, Kill Bill
```

The `servers` map is the one place you change to add, remove or resize a server. Everything else (instances, DNS, security rules, tags) is derived from it.

## Modules

Ten small modules. Each does one thing, takes plain inputs, and returns ids and addresses as outputs.

| Module | Inputs | Creates | Outputs |
| --- | --- | --- | --- |
| **network** | `env`, `compartment_id`, `cidr`, `subnets`, `bastion_subnet_key`, `bastion_client_cidrs`, `tags` | VCN (no internet gateway, no peering), NAT gateway, service gateway, private subnets with one route table each, the default security list emptied and the default route table and DHCP options taken over, network security groups (`internal`, `db-client`, `mysql`), a closed bastion (`<env>bastion`) | `vcn_id`, `vcn_cidr`, `subnet_ids`, `nsg_ids`, `nat_gateway_id`, `service_gateway_id`, `bastion_id`, `bastion_client_cidrs` |
| **server** | `env`, `role`, `compartment_id`, `availability_domain`, `ocpus`, `memory_gb`, `boot_gb`, `subnet_id`, `nsg_ids`, `ssh_public_keys`, `region`, `token_secret_id`, `alarm_topic_id`, `alarm_thresholds`, `tags` | One `VM.Standard.A1.Flex` instance with Ubuntu 24.04 (aarch64), no public IP, legacy metadata endpoint off; cloud-init that reads the tunnel token from the vault and starts `cloudflared`; alarms `down`, `cpu`, `memory`; freeform tags | `id`, `private_ip`, `name`, `role`, `alarm_ids` (no `public_ip`) |
| **dns** | `zone_id`, `records` (name, type, content, proxied) | Cloudflare DNS records | record ids |
| **r2** | `account_id`, `buckets` (name, lifecycle days) | R2 buckets with lifecycle rules that delete old backups | bucket names |
| **pages** | `account_id`, `projects` (name, production branch, custom domain) | Pages projects and their custom domains | project subdomains |
| **budget** | `compartment_id`, `amount`, `alert_email` | One tenancy budget of 20 USD a month, with alerts at 1 USD (any spend at all), 50% and 100%, plus a forecast alert | budget id |
| mysql | compartment\_id, subnet\_id, nsg\_ids, admin\_password | The MySQL HeatWave DB system, shape MySQL.Free, 50 GB, deletion protection on | endpoint\_ip, port, id |
| monitoring | compartment\_id, alert\_email, server\_ids, mysql\_id, zone\_id | OCI Notifications topic, alarms per server and for MySQL storage, Cloudflare notification policies | topic\_id |
| storage | compartment\_id, buckets (name, versioning, lifecycle days) | Private OCI Object Storage buckets for app files, a dedicated storage user limited to those buckets, and its S3-compatible access key | bucket names, S3 endpoint, access key (sensitive) |

The eighth module, **tunnel**, takes `account_id`, `zone_id` and a list of hostnames with the local service each one points to (for example `appliedintelligent.com` to `http://localhost:80`, where Caddy listens). It creates the Cloudflare Tunnel, its routing config and a proxied DNS record per hostname, and outputs the tunnel tokens as sensitive values. It makes one tunnel per server (app, workers, and dev, and uat while it exists), the SSH hostnames (ssh-app, ssh-workers, ssh-dev, ssh-uat), Grafana's hostname, T3 Code's hostname (code.appliedintelligent.com), and the Cloudflare Access applications and policies in front of them: your email for people, a service token for CI. Domain registration settings (auto-renew, lock, privacy) are verified, not written: `cloudflare_registrar_domain` existed only in Cloudflare provider v4, and v5 has no registrar resource, so the **domains** module reads them from the Registrar API and fails the plan on a mismatch (spec 002, exception E1).

**MySQL module notes**

- The main database for apps, Keycloak and Kill Bill, prod and staging, each with its own database and user. Free systems are standalone only (no high availability) and use fixed shape `MySQL.Free` and 50 GB storage, [per Oracle's Always Free guide](https://docs.oracle.com/en-us/iaas/mysql-database/doc/creating-always-free-db-system.html).
- Free storage cannot grow. To grow, change it to a paid shape (it then becomes a charged system whose storage can be increased) or restore a backup into a bigger paid system.
- Do not set `mysql_version`. Oracle upgrades free systems automatically, and a changed version in Terraform [forces the DB system to be recreated](https://blogs.oracle.com/mysql/?p=3384). Add `lifecycle { ignore_changes = [mysql_version, configuration_id] }`.
- Place it in the data subnet with only the `mysql` NSG (port 3306 from `app` and `workers`).
- Automatic backups keep only 1 day, so pons also dumps it to R2 every night.
- terra creates only the admin user. pons creates every database and user.

**Storage module notes**

- App files (uploads, media, exports, files the agents and media jobs work on) go to OCI Object Storage, never to a server's disk, so any server can handle any request. Backups stay on Cloudflare R2, with a different company from the servers.
- Two private buckets, `ai-media-prod` and `ai-media-staging`, so staging can never touch prod files. Versioning on for prod.
- Apps use the S3-compatible API (`https://<namespace>.compat.objectstorage.<region>.oraclecloud.com`), so the same code works with R2 or any S3 store later.
- Access is a Customer Secret Key on a dedicated `app-storage` user whose policy covers only the media buckets. terra outputs the key as sensitive; pons stores it per environment.
- Servers reach the buckets through the VCN's service gateway, not the NAT gateway.
- Files users download often are served through Cloudflare (a `media.appliedintelligent.com` route) so repeat downloads come from Cloudflare's cache.
- The free allowance is 20 GB shared with the Terraform state (a few kilobytes). Add a storage alarm at 15 GB.

**Server module notes**

```hcl
resource "oci_core_instance" "this" {
  availability_domain = var.availability_domain
  compartment_id      = var.compartment_id
  display_name        = "${var.env}-${var.name}"
  shape               = "VM.Standard.A1.Flex"  # every server: prod, dev and uat

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_gb
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu_arm.images[0].id
    boot_volume_size_in_gbs = var.boot_gb
  }

  create_vnic_details {
    subnet_id        = var.subnet_id
    nsg_ids          = var.nsg_ids
    assign_public_ip = false
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data           = base64encode(local.cloud_init)
  }

  freeform_tags = { env = var.env, role = var.role, managed_by = "terra" }

  lifecycle {
    ignore_changes = [
      source_details[0].source_id,      # a new image release never replaces a server
      metadata["user_data"],            # boot data runs once
      metadata["ssh_authorized_keys"],  # keys change through pons, not by replacing the server
      availability_domain,              # a server made by a capacity retry stays where it is
    ]
    # prevent_destroy cannot read a variable; see the note below
  }
}
```

- `ignore_changes` on the image stops a new Ubuntu image release from replacing a running server. OS updates are pons's job.
- No server gets a public IP. DNS points at the Cloudflare Tunnel, not at an address, so a rebuilt server needs no DNS change.
- Terraform cannot put `prevent_destroy` behind a variable. Protect prod by requiring approval on apply and by reviewing any plan that says "destroy".

## Networking and security

No server has a public IP address, and no server accepts connections from the internet. Web traffic reaches the app server through a Cloudflare Tunnel, which the server opens outward to Cloudflare. Admin SSH, deploys and Grafana go through the same tunnels, behind Cloudflare Access. Servers reach the internet only outward, through the NAT gateway, for OS updates and image pulls.

NAT gateways are not available to accounts that only use Always Free resources ([Oracle community thread](https://community.oracle.com/CustomerConnect/discussion/616587/allow-using-nat-service-gateways-instead-of-ephemeral-public-ips-in-always-free-tier)), so this design needs the Pay As You Go upgrade, which is already in the plan.

&#91;embedded content: prod and UAT networks · who can reach what\]

Visitors reach the app server only through the Tunnel; you and GitHub Actions reach a server's SSH only through Cloudflare Access. The databases accept connections only from the app and workers servers. The UAT network is separate and exists only during a test.

**Address plan**

| Network | CIDR | Holds |
| --- | --- | --- |
| prod VCN | 10.10.0.0/16 | All production servers; one NAT gateway for outbound traffic |
| prod app subnet (private) | 10.10.1.0/24 | `app` server |
| prod data subnet (private) | 10.10.2.0/24 | `workers`, MySQL HeatWave |
| uat VCN | 10.20.0.0/16 | The throwaway UAT server; outbound through its own NAT gateway (the NAT limit is raised to 3, spec 005) |
| uat subnet (private) | 10.20.1.0/24 | `uat` server |
| dev VCN, one private subnet | 10.30.0.0/16, subnet 10.30.1.0/24 | dev server; outbound path decided in the dev brief (one NAT gateway per region); no peering to prod |

**Network security groups**

| NSG | Inbound | From |
| --- | --- | --- |
| `internal` | All TCP | Servers in the same VCN |
| `mysql` | TCP 3306 | `app` and `workers` NSG members only |
| (none) | Nothing | The internet: no rule anywhere allows inbound traffic from outside the VCN |

There is no `web` or `ssh` rule. The tunnels are outbound connections, and SSH travels inside them, so nothing needs an open inbound port.

**Cloudflare Tunnel.** A small program, `cloudflared`, runs on the app server and keeps an outbound connection open to Cloudflare. Cloudflare sends visitor requests down that connection to Caddy. [Cloudflare's docs](https://developers.cloudflare.com/tunnel/concepts/) describe it the same way: the connection starts inside your network, so the server needs no public IP or open inbound port. Tunnels are [free for any organisation](https://www.cloudflare.com/en-gb/products/tunnel). terra creates the tunnel, its public hostnames (`appliedintelligent.com`, `staging.appliedintelligent.com`, app subdomains) and their DNS records; pons installs `cloudflared` with the tunnel token. Run two `cloudflared` copies (on `app` and `workers`) if you want the site to survive one server restarting.

**How updates reach the servers.** There is no jump server, bastion or VPN to run. Each server's Cloudflare Tunnel also carries SSH: terra publishes `ssh-app.appliedintelligent.com` and `ssh-workers.appliedintelligent.com` as SSH routes in the tunnels, with Cloudflare Access in front. From your laptop you run `ssh` with `cloudflared access ssh` as the proxy command and log in once in the browser (your email, a one-time code or GitHub). GitHub Actions does the same with a Cloudflare Access service token, so pons's Ansible reaches the servers with no open port. Cloudflare Zero Trust is [free for teams under 50 users](https://www.cloudflare.com/plans/sase-zero-trust.md). Servers fetch their own OS updates and Docker images outward through the NAT gateway.

**Break-glass access.** If Cloudflare itself is down, use the OCI Bastion service: free, time-limited SSH sessions into the private subnets from a laptop. terra enables it but creates no sessions. The bastion's allow-list holds a documentation address until an incident; the owner widens it to their own /32 by PR, and the `internal` NSG allows SSH only from the bastion's private address (runbook `bastion-break-glass`). (Tailscale was considered and dropped: its free plan is for non-commercial use only.)

**First boot.** cloud-init does one thing: installs `cloudflared` and starts it with that server's tunnel token. terra stores the token only in the environment's vault (`server-<role>-tunnel-token`); the boot data carries just the secret's id, and the server reads the token with its own instance identity into a root-only env file that `cloudflared` loads (spec 004 research R5). The server's tunnel comes up within a minute, so even the very first deploy needs no open port. After that, pons owns `cloudflared` upgrades.

**Hardening done by terra**

- No public IPs on any server, including the UAT server (`assign_public_ip = false`).
- No inbound rule from the internet in any NSG or security list.
- Instance metadata service v1 disabled (`instance_options { are_legacy_imds_endpoints_disabled = true }`).
- Boot volumes encrypted with Oracle-managed keys (the default).
- Separate compartments for prod and UAT, so a UAT policy mistake cannot reach prod resources.

## Capacity rules

terra refuses a plan that would leave the free allowance, so a typo in `servers` cannot quietly create a bill.

**The limits to enforce**

| Limit | Value | Source |
| --- | --- | --- |
| Arm cores across all A1 servers | `free_ocpus` variable: 2 by default, 4 once the first Pay As You Go invoice confirms it is free | OCI Always Free (see environments note) |
| Arm memory across all A1 servers | `free_memory_gb`: 12 by default, 24 if confirmed | OCI Always Free |
| Number of servers | 4 at most | Each boot volume is at least 50 GB, [so up to four instances fit](https://docs.oracle.com/en-us/iaas/Content/FreeTier/resourceref.htm) |
| Block storage (boot plus block volumes) | 200 GB total | OCI Always Free |
| MySQL HeatWave free systems | 1 per tenancy, home region, 50 GB fixed storage | OCI Always Free |
| Object Storage | 20 GB total (media buckets plus Terraform state) | OCI Always Free |

**Every server uses the A1 shape, and the free hours are shared.** Oracle counts free A1 hours across the whole tenancy, not per server. Beyond the free amount, A1 costs [$0.01 per OCPU-hour and $0.0015 per GB-hour](https://www.oracle.com/il/cloud/compute/arm/). With `app`, `workers` and an always-on `dev`, A1 use is 3 cores and 18 GB: 1 core and 6 GB over today's free 2 cores and 12 GB, about $14 a month. If 4 cores and 24 GB is confirmed free, all of it, including `dev` and UAT runs, fits inside the free allowance. Because each stack's check can only see its own servers, the tenancy budget alert is the real guard.

**Server sizes.** Every server uses shape `VM.Standard.A1.Flex` (Ampere Arm) with Ubuntu 24.04 aarch64. Cores and memory come in whole steps and can be changed later with a reboot; boot volumes can grow but never shrink.

| Server | Shape | Size | Boot volume | Cost today (2 cores, 12 GB free) | Cost if 4 cores, 24 GB is confirmed |
| --- | --- | --- | --- | --- | --- |
| `app` (apps prod + staging, Caddy, Keycloak, Kill Bill, cloudflared) | A1 | 1 core, 6 GB | 50 GB | free | free |
| `workers` (agents, jobs, PostgreSQL for AI, monitoring) | A1 | 1 core, 6 GB | 100 GB | free | free |
| `dev` (T3 Code and coding agents) | A1 | 1 core, 6 GB | 50 GB | about $14 a month if always on; less if stopped when idle | free |
| `uat` (temporary) | A1 | 1 core, 6 GB | 50 GB | under 1 cent per 3-hour run on the 4-core/24 GB allowance; about $0.07 at most otherwise (spec 005) | free |
| MySQL HeatWave (managed, main database) | managed | 8 GB memory, 50 GB storage | n/a | free | free |
| **A1 total** |  | 3 cores, 18 GB (4 cores, 24 GB while UAT runs) | 194 of 200 GB free |  |  |

Prod stays at 1 core and 6 GB per server so the always-on prod servers fit the free allowance under any reading of Oracle's limits. While `uat` exists, disks total 241 GB; the extra 41 GB for a few hours costs a fraction of a cent.

Moving the main database to the free managed MySQL removes the `db` server, so the free allowance is split between `app` and `workers` from day one, and all of it goes to prod. PostgreSQL with pgvector, used only for AI data (embeddings and agent memory), runs on `workers` beside the agents that use it, with a memory limit of about 1 GB; `workers` gets the 100 GB disk to hold it. At 1 core and 6 GB each, both servers are tight; they move to 2 cores and 12 GB each as soon as 4 cores and 24 GB is confirmed free.

**Enforce it in code** (in `stacks/prod/main.tf`):

```hcl
locals {
  total_ocpus  = sum([for s in var.servers : s.ocpus])
  total_memory = sum([for s in var.servers : s.memory_gb])
  total_boot   = sum([for s in var.servers : s.boot_gb])
}

check "free_tier" {
  assert {
    condition     = local.total_ocpus <= var.free_ocpus - var.uat_reserve_ocpus
    error_message = "Servers use ${local.total_ocpus} OCPUs; the free limit leaves ${var.free_ocpus - var.uat_reserve_ocpus}."
  }
}
```

A `check` block only warns. For a hard stop, put the same condition in a `precondition` inside the server module call, or as a `validation` on the `servers` variable that compares against the limit variables. Use the hard stop for prod.

**Out-of-capacity errors**

OCI often answers "Out of host capacity" for Arm in busy regions. Handle it like this:

- The server module takes an availability domain; the stack picks it from the sorted list with `availability_domain_offset` (default 0). Only the retry step sets the offset.
- For prod, `apply.yml` runs `scripts/capacity-retry.sh`: up to 3 attempts, 10 minutes apart, only when the error contains "Out of host capacity". Each retry re-plans with the next offset and applies only if the new plan stays inside the reviewed counts (runbook `capacity-retry`).
- Pay As You Go accounts tend to get capacity more easily; this is another reason to upgrade.
- Create the prod servers once and keep them. Resizing an A1 instance's cores and memory works in place and is far less likely to hit capacity limits than creating a new one.

## Handover to pons

pons finds servers by their tags, not by reading terra's state, so the two repos never share files or credentials beyond a read-only OCI key.

**Tags on every resource**

| Tag | Values | Used by |
| --- | --- | --- |
| `env` | `prod`, `uat` | pons inventory groups, cost reports |
| `role` | `app`, `workers`, `uat` | pons inventory groups (which playbooks run where) |
| `managed_by` | `terra` | Spotting resources created by hand |
| `stack` | `global`, `prod`, `uat` | Tracing a resource back to its state file |

**Inventory.** pons uses Ansible's OCI dynamic inventory plugin (`oracle.oci.oci`), filtered on `freeform_tags.managed_by == "terra"` and grouped by `env` and `role`. A new server added to `servers` in terra shows up in pons on the next run with no extra step. pons uses a separate OCI user with read-only `inspect`/`read` permissions on instances.

**Outputs terra publishes** (for people and for pons variables):

| Output | Example | Consumed by |
| --- | --- | --- |
| `tunnel_token_secret_ids` | `{ app = "ocid1.vaultsecret…" }` | The server itself, at first boot (pons re-reads it after a rotation) |
| `access_ci_client_id`, `access_ci_secret_id` | `…access`, `ocid1.vaultsecret…` | pons reads the CI Access token from the vault (`pons-access-ci`) |
| `server_private_ips` | `{ app = "10.10.1.10", workers = "10.10.2.10" }` | pons group vars (database host for apps) |
| `r2_buckets` | `ai-backups-prod`, `ai-backups-staging` | pons backup jobs |
| `pages_projects` | `site`, `blog-1`, `blog-2` | fabrica deploy workflows |
| mysql\_endpoint | 10.10.2.20:3306 | pons secrets for apps, Keycloak and Kill Bill |
| media\_buckets, s3\_endpoint, storage\_key (sensitive) | ai-media-prod, ai-media-staging | pons secrets for the apps and workers |

The apply workflow writes these to the job summary. Copy changed values into pons GitHub variables when they change, which is rare.

**Secrets.** terra never creates app secrets. It handles four secrets: the S3-compatible key for the media buckets (created by terra, output as sensitive), the MySQL admin password (from a GitHub Environment secret), the Cloudflare Tunnel tokens (created by terra, stored only in the environment's vault and read by the server itself) and the Cloudflare Access service token for CI (created by terra, stored only in the vault as `pons-access-ci`, read by pons). Neither is an output. It still ends up in state, which is why the state bucket is private and versioned and only the CI user and you can read it. R2 access keys for backups are made by hand in the Cloudflare dashboard and stored only in pons's GitHub secrets.

## Monitoring

Monitoring is self-hosted Prometheus, Grafana and Loki, run on `workers` and installed by pons. terra's part is small: the alarms the cloud providers raise themselves, and one outside check that notices when the monitoring stack itself is down.

| Piece | Repo | What it is |
| --- | --- | --- |
| Prometheus, Alertmanager, Loki, Grafana | pons | Containers on `workers`, data on its 100 GB disk |
| Grafana Alloy on every server | pons | Collects host and container metrics for Prometheus and ships logs to Loki ([Promtail reached end of life on 2 March 2026](https://grafana.com/docs/alloy/latest/set-up/migrate/from-promtail/), so Alloy replaces it) |
| Exporters | pons | `mysqld_exporter` for the managed MySQL, `postgres_exporter` for the AI database, Caddy's own metrics |
| Dashboards and alert rules | pons | Kept as files in pons and loaded by Grafana and Prometheus at start-up |
| App metrics and traces | fabrica | Each app exposes `/metrics`; errors and traces later |
| OCI alarms and a notification topic | terra | Server down, CPU or memory high (made by the `server` module for every server, to the `prod-alerts` topic), MySQL storage over 70%; email via an OCI Notifications topic |
| Budget alert | terra | Already in the `global` stack |
| Cloudflare notifications | terra | Tunnel disconnected, origin errors |
| Outside uptime and heartbeat check | terra | Better Stack, free plan (10 monitors, 10 heartbeats, 3-minute checks, 1 status page), set up with its Terraform provider: uptime monitors for the public sites, a heartbeat that Alertmanager pings every minute (5-minute grace), and a status page at status.appliedintelligent.com. The heartbeat URL is a sensitive output copied into pons's secrets |

**Why an outside check is required.** A self-hosted stack cannot warn you when the server it runs on is down. Alertmanager fires a constant `Watchdog` alert to the outside service; silence from it is the alarm.

**Access.** Grafana is published at `grafana.appliedintelligent.com` through the `workers` tunnel, behind Cloudflare Access: only the emails in the policy can reach it, and every request is checked by Cloudflare before it touches the server. Grafana keeps its own login as a second layer.

**What one stack watches.** Prod and staging, labelled `env=prod` and `env=staging`. The UAT server gets the same OCI alarms as a prod server, sent to the low-priority `uat-alerts` topic (spec 005).

**Memory limits on `workers`** (6 GB): Prometheus 512 MB, Loki 512 MB, Grafana 256 MB, Alertmanager 64 MB, PostgreSQL 1 GB, Alloy 128 MB; the rest is for agents and jobs. Retention: metrics 15 days, logs 7 days. These are starting limits to tune once real usage is visible.

**terra additions:** a `monitoring` module with the OCI Notifications topic, one alarm per server, the MySQL storage alarm, and the Cloudflare notification policies. The internal NSG already lets Prometheus on `workers` reach the exporters on `app`.

## CI/CD

Four GitHub Actions workflows. Nobody runs `terraform apply` against `global` or `prod` from a laptop once CI works.

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `plan.yml` | Pull request touching `stacks/**` or `modules/**` | Detects which stacks changed; runs `fmt -check`, `validate`, `tflint`, `trivy config`, then `terraform plan` per changed stack; posts the plan as a PR comment; fails if the plan destroys anything in `prod` unless the PR has the label `allow-destroy` |
| `apply.yml` | Push to `main` | Re-plans each changed stack and applies it inside the GitHub Environment `infra-prod` (required reviewer: you, wait timer optional). `global` before `prod` |
| `uat.yml` | Manual (`workflow_dispatch`, "Use workflow from" the branch) with input `action: create` or `destroy` | Applies `stacks/uat` from that branch with the `terraform-uat` credential only; on create, lists the handover pons needs (SSH hostname, private IP, tags, compartment, Access token secret id) and sets the commit status `uat-tested`. Destroy uses the commit that created the uat |
| `uat-reaper.yml` | Schedule, every hour | Destroys `stacks/uat` if any VCN or instance in `ai/uat` is more than 3 hours old by OCI's own creation time (the `created_at` tag is informative only: a branch could rewrite it), so a forgotten test never eats the free allowance |

**Infra change flow**

1. Open a PR in terra (or a server-level PR in pons).
2. Run `uat.yml` with `create` on that branch. terra builds the throwaway server and marks the commit `uat-tested` (the `uat-required` check marks a server-level PR red until then).
3. pons runs its full playbook against the UAT server, using the handover in the run summary, then its smoke checks.
4. Run `uat.yml` with `destroy` (or let the reaper do it).
5. Merge. `apply.yml` waits for your approval, then applies to prod.

**Workflow details worth getting right**

- Use `concurrency: terra-${{ stack }}` so two runs never touch the same stack at once (state locking is the second line of defence).
- Save the plan file from the plan step and apply exactly that file in `apply.yml` only if you apply in the same run; otherwise re-plan on `main`. Re-planning is simpler and fine for a solo team.
- Pass OCI credentials as `TF_VAR_*` and `OCI_*` environment variables from secrets; write the private key to a temp file with `0600` permissions and delete it at the end.
- Use the `hashicorp/setup-terraform` action with the version read from `.terraform-version`.
- Cache `.terraform/providers` keyed on the lock file to speed up runs.
- Turn on branch protection for `main`: PR required, `plan.yml` must pass.

**Drift check.** Add a weekly scheduled `plan` of `global` and `prod` that opens an issue if the plan is not empty. That catches changes made by hand in the OCI or Cloudflare dashboards.

## Conventions

**Naming**

| Thing | Pattern | Example |
| --- | --- | --- |
| OCI display names | `<env>-<role>` | `prod-app`, `prod-db`, `uat-app` |
| Network pieces | `<env>-<kind>` (bastion: `<env>bastion`, letters and digits only) | `prod-vcn`, `prod-app`, `prod-nsg-internal`, `prodbastion` |
| Terraform resource names | `this` for the single main resource in a module, otherwise a short noun | `oci_core_instance.this`, `oci_core_subnet.private` |
| Variables and outputs | snake\_case, units in the name | `memory_gb`, `boot_gb`, `server_private_ips` |
| R2 buckets | `ai-<purpose>-<env>` | `ai-backups-prod` |
| Hostnames | `<role>.<subnet>.<env>.oraclevcn.com` (OCI's built-in VCN DNS; set the VCN and subnet DNS labels to match) | `db.private.prod.oraclevcn.com` |

**Code style**

- `terraform fmt` on every commit (pre-commit hook).
- Every variable has a `type` and a `description`; add a `validation` where a wrong value is costly (CIDRs, sizes, shapes).
- No hard-coded OCIDs. Look them up with data sources (images, availability domains, the object storage namespace) or pass them as variables.
- Modules never configure providers; stacks do.
- Comments explain why, not what.

**Checks run in pre-commit and CI**

| Tool | Catches |
| --- | --- |
| `terraform fmt -check` and `terraform validate` | Formatting and syntax |
| `tflint` | Unused variables, deprecated arguments, naming |
| `trivy config` | Open security rules, public buckets, unencrypted volumes |
| `terraform-docs` | Keeps each module README's inputs and outputs table current |

**Commits and PRs**

- One stack per PR where possible, so a plan comment is short enough to read properly.
- PR title says what changes in the real world: "Add workers server (1 OCPU, 6 GB)", not "update tfvars".
- Never edit state by hand. Use `terraform state mv` or `moved` blocks for refactors, and `import` blocks to adopt anything created in the dashboard.

## Build order

Eight milestones, each ending with something you can see working. Tick them off as you go.

- [ ] **1. Accounts.** OCI tenancy in the chosen home region, upgraded to Pay As You Go; Cloudflare zone active; terra repo created with the layout above, `.terraform-version`, pre-commit and `.tflint.hcl`.

  Done when: `pre-commit run --all-files` passes on the empty repo.
- [ ] **2. Bootstrap.** `bootstrap/` creates the compartments, vaults, three state stores and every identity (spec 001); first run from the laptop, then state moved and CI with approval. `checks.yml`, `plan.yml` and `apply.yml` are wired up here.

  Done when: the bucket exists and the CI user's key works with `oci os ns get`.
- [ ] **3. Global stack.** The tenancy budget (20 USD, alerts from 1 USD), Cloudflare zone settings.

  Done when: a PR shows a plan comment and merging applies after your approval.
- [ ] **4. Network module and prod network.** VCN, subnets, gateways, NSGs.

  Done when: the plan shows only network resources and the console shows the VCN.
- [ ] **5. Server module and the `app` server.** Cloudflare Tunnel with routes for `appliedintelligent.com` and `staging.appliedintelligent.com`, capacity checks in place.

  Done when: you can SSH in through Cloudflare Access and `curl` through Cloudflare reaches the server (a default Caddy page from pons, or a temporary `python3 -m http.server`).
- [ ] **6. UAT stack and workflows.** `stacks/uat`, `uat.yml` and `uat-reaper.yml`.

  Done when: you can create and destroy a UAT server from the Actions tab, and the reaper removes one you left running.
- [ ] **7. Database pieces.** The MySQL HeatWave DB system in the data subnet, with deletion protection on.

  Done when: from the app server you can reach MySQL on port 3306, and nothing outside the VCN can.
- [ ] **8. Cloudflare extras.** R2 backup buckets with lifecycle rules and Pages projects for the company site and blogs.

  Done when: a test file uploads to R2 and a hello-world page deploys to Pages on its custom domain.
- [ ] **9. Dev stack (when you want T3 Code).** `stacks/dev`: its own network, one A1 server, tunnel and Access apps; pons adds a `dev` role (Node, git, agent CLIs, T3 Code).

  Done when: `code.appliedintelligent.com` opens T3 Code after the Cloudflare login, and the dev server cannot reach MySQL or the prod servers.

After milestone 5 you can start pons in parallel, since it only needs a reachable server. Create `workers` in milestone 5 alongside `app`: both are entries in the `servers` map.

## Risks and open questions

| Risk | Effect | What we do |
| --- | --- | --- |
| Oracle changes the free allowance again | Servers suddenly cost money | Tenancy budget with alerts from 1 USD; capacity limits are variables; design fits 2 cores and 12 GB |
| Oracle reclaims idle free instances | A server is stopped | Pay As You Go accounts are not subject to idle reclamation of Always Free instances in the same way; confirm after upgrading |
| No Arm capacity in the home region | New servers or UAT fail to create | Keep prod servers; resize in place; retry across availability domains |
| A plan destroys a prod server | Data loss | Destroy guard in `plan.yml`, approval on apply, nightly backups to R2 |
| One shared database server fails | All apps down | Nightly dumps to R2; a tested restore procedure in pons; boot volume backups (5 free) |
| State bucket deleted or corrupted | terra cannot plan | Bucket versioning; only CI user and you have access |
| MySQL auto-upgrade breaks an app, Keycloak or Kill Bill | Login, billing or an app down | Set the maintenance window; read release notes; staging shares the same server, so it sees the upgrade at the same time, which makes nightly R2 dumps essential |
| The free MySQL's 50 GB fills up | Writes fail | Storage alarm at 70%; move to a paid shape before it fills |

**Open questions**

- Which home region? It decides latency for users and Arm capacity, and cannot change later.
- Is 4 cores and 24 GB free on Pay As You Go? Decide after the first invoice; until then `free_ocpus = 2`.
- Should your laptop also use the Cloudflare WARP client (direct access to private IPs) instead of per-host SSH hostnames?
- When the free MySQL's fixed 50 GB fills up: move to a paid MySQL shape, where storage can grow, or first move staging's databases off it?
- Should Cloudflare R2 and Pages be managed by terra, or created by hand once? terra is assumed, but the v5 Pages resource has had drift bugs; keep Pages in a separate module so it can be dropped if it misbehaves.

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
