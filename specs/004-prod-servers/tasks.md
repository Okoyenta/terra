---

description: "Task list for the first prod servers: app and workers behind Cloudflare Tunnel and Access"
---

# Tasks: First Prod Servers — app and workers behind Cloudflare

**Input**: Design documents from `specs/004-prod-servers/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Included, because the spec requires them (US8, FR-021). Test tasks come first in each
story and must fail before their implementation exists. Static guarantees are trivy checks;
value guarantees are `terraform test` runs (plan only, mocks).

**Organization**: grouped by user story. **Delivery is three PRs in a fixed order** (research
R14):

- **PR 1, bootstrap**: Phase 2a.
- **PR 2, global**: Phase 2b.
- **PR 3, prod**: Phases 1, 3–10 and 11.

PR 3 is merged only after PRs 1 and 2 are applied.

**Agent rule**: tasks marked **(owner)** do one of the following, and only the owner does them:

- apply;
- create tokens or keys outside the repo;
- touch a server or the console;
- record real proofs.

Applies go through `apply.yml` on `main` with the reviewed counts. Agents run `plan`, tests and
checks, never apply, and never read `*.tfvars`, state or keys (CLAUDE.md; constitution Agent
Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US8 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: empty module roots and the prod providers, so `init` and `validate` pass.

- [X] T001 [P] Create `modules/server/` with `versions.tf` (`oracle/oci ~> 9.15`, no provider block) and empty `main.tf`, `alarms.tf`, `variables.tf`, `outputs.tf`, plus an empty `cloud-init.sh.tftpl`. Follow `modules/network` for layout and header comments.
- [X] T002 [P] Create `modules/tunnel/` with `versions.tf` (`cloudflare/cloudflare ~> 5.30`, `oracle/oci ~> 9.15`, `hashicorp/random ~> 3.7`) and empty `main.tf`, `access.tf`, `variables.tf`, `outputs.tf`.
- [X] T003 [P] Create `modules/access/` with `versions.tf` (`cloudflare/cloudflare ~> 5.30`, `oracle/oci ~> 9.15`) and empty `main.tf`, `variables.tf`, `outputs.tf`.
- [X] T004 [P] Create `modules/uptime-monitor/` with `versions.tf` (`BetterStackHQ/better-uptime`, pinned to the current minor) and empty `main.tf`, `variables.tf`, `outputs.tf`.
- [X] T005 Update the prod providers, per contracts/prod-stack-and-ci.md:
  - `stacks/prod/versions.tf`: add the `cloudflare`, `random` and `better-uptime` providers.
  - `stacks/prod/providers.tf`: add `provider "cloudflare" {}` and `provider "betteruptime" {}`, with comments that the tokens come from `CLOUDFLARE_API_TOKEN` and `BETTERUPTIME_API_TOKEN`.
  - Regenerate `stacks/prod/.terraform.lock.hcl` with `terraform -chdir=stacks/prod init -backend=false` and then `terraform -chdir=stacks/prod providers lock -platform=linux_arm64 -platform=linux_amd64`.
- [X] T006 [P] Add `BETTERUPTIME_` to the credential-leak regex in `scripts/run-tests.sh`.
- [ ] T007 (owner) Commit the public SSH keys `stacks/prod/keys/owner.pub` and `stacks/prod/keys/pons-ci.pub`. They are public halves only (research R8).
- [ ] T008 (owner) Create the Better Stack team Uptime token "terra" and store it as `BETTERUPTIME_API_TOKEN` in the GitHub environments `everyday-apply` and `everyday-plan` (research R12). For `everyday-plan`, first create a read-only token if Better Stack offers one, and keep it if T084 shows it refreshes.

---

## Phase 2a: Foundational — PR 1, bootstrap (R13)

**Purpose**: the Cloudflare rights that prod plans and applies need, and the pons secret name.

**⚠️ CRITICAL**: prod plans fail without this. Apply it before PR 3 merges.

- [X] T009 Write tests first in `bootstrap/tests/invariants.tftest.hcl`:
  - every global-plan account and zone permission group ends in ` Read`;
  - the global-plan groups include `Cloudflare Tunnel Read`, `Access: Apps and Policies Read`, `Access: Service Tokens Read` and `Notifications Read`;
  - the everyday groups include `Notifications Write`;
  - the `pons` policy names `pons-access-ci`.
- [X] T010 Extend the defaults in `bootstrap/variables.tf` as contracts/bootstrap-and-global.md PR 1 lists:
  - `everyday_account_permissions` += `Notifications Write`;
  - `global_plan_account_permissions` += the four Read groups;
  - `pons_secret_names` += `pons-access-ci`.
- [X] T011 [P] Update the comment on `global-plan` in `bootstrap/cloudflare.tf`: it is the read token of every everyday plan and drift run (global and prod).
- [X] T012 [P] Add the rows `server-app-tunnel-token`, `server-workers-tunnel-token` (readers: prod servers) and `pons-access-ci` (reader: pons) to `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md`.
- [ ] T013 Run `scripts/run-tests.sh` and `pre-commit run --all-files`. Open PR 1 titled "Let everyday plans read tunnels, Access and notifications; let pons read the CI Access token (no spend)".
  - Check that the plan comment shows `~ update` in place for tokens `everyday` and `global-plan` and for policy `pons-policy` (expect `0 to add, 3 to change, 0 to destroy`).
  - Any `-/+` on a token is a stop: report it to the owner.
- [ ] T014 (owner) Merge PR 1 and apply root `bootstrap` with the reviewed counts. The token values stay the same, so no GitHub secret changes.

---

## Phase 2b: Foundational — PR 2, global (R6, FR-013, FR-014)

**Purpose**: free the apex for the tunnel, and make global's check for records not in code accept
hostnames prod owns.

**⚠️ CRITICAL**: apply before PR 3 merges. Otherwise the apex CNAME fails, and global's next plan
fails on the prod CNAMEs.

- [X] T015 Write tests first in `modules/dns/tests/dns.tftest.hcl`. Use `live_record_keys` to feed live records (data-model.md "Hostname ownership"):
  - a `CNAME <owned name> <uuid>.cfargotunnel.com` passes;
  - an `A` record at an owned name fails;
  - a CNAME at an owned name to another target fails;
  - a tunnel CNAME at a name that is not owned fails;
  - a key of `records_owned_elsewhere` outside `zone_name` is rejected.
- [X] T016 Add `records_owned_elsewhere` (map(string), default `{}`) to `modules/dns/variables.tf`. Validate that values are in `prod`, `uat`, `dev` and that keys are lower-case names inside `var.zone_name`. Extend `local.unmanaged_keys` in `modules/dns/main.tf` so a live record is skipped only when all three conditions of data-model.md "Hostname ownership" hold. The guard needs the live record's type, name and content separately, so keep a parallel structure; do not parse the key string.
- [X] T017 [P] In `stacks/global/domains.tf`, pass `records_owned_elsewhere = try(each.value.records_owned_elsewhere, {})` to `module.dns`.
- [X] T018 In `stacks/global/domain_appliedintelligent_com.tf`:
  - delete record `a-root`;
  - add `records_owned_elsewhere`, mapping `appliedintelligent.com`, `staging.appliedintelligent.com`, `ssh-app.appliedintelligent.com`, `ssh-workers.appliedintelligent.com` and `grafana.appliedintelligent.com` to `"prod"`;
  - keep the header comment accurate (the apex moved to prod in spec 004).
- [X] T019 [P] Extend `stacks/global/tests/global.tftest.hcl`: there is no A record at the apex, and the owned names are exactly the five.
- [X] T020 [P] Add a note to `docs/runbook.md` `unmanaged-dns` and `drift`: tunnel CNAMEs at prod-owned names are expected. Any other record at those names still fails.
- [ ] T021 Regenerate `modules/dns/README.md` (terraform-docs), then run `scripts/run-tests.sh` and `pre-commit run --all-files`. Open PR 2 titled "Remove the unused apex address record of appliedintelligent.com and let prod own its tunnel hostnames (no spend)".
  - The PR states why (spec US5), and the rollback (re-add the record).
  - Expected plan: `0 to add, 0 to change, 1 to destroy`.
- [ ] T022 (owner) Merge PR 2, apply root `global`, then run `drift.yml` by hand. global stays green.

**Checkpoint**: prod can now plan with Cloudflare objects, and the apex is free.

---

## Phase 3: User Story 1 — Two prod servers, sized from one list, inside the free allowance (P1) 🎯 MVP

**Goal**: `var.servers` holds `app` and `workers`. Plans over the free allowance fail. The server
module creates A1 Ubuntu instances.

**Independent Test**: the prod plan adds exactly two instances with the stated sizes. Each
over-limit change fails the plan, naming the limit (quickstart §1, §3 US1).

### Tests for User Story 1

- [X] T023 [P] [US1] Write `modules/server/tests/server.tftest.hcl` with `mock_provider "oci"`, `override_data` for `data.oci_core_images.ubuntu_arm` (one image), and valid default variables. Cover:
  - the shape is `VM.Standard.A1.Flex`;
  - `shape_config` is `ocpus` / `memory_in_gbs`;
  - the boot size is `boot_gb`;
  - the display name is `<env>-<role>`;
  - the image filter values are those of research R3;
  - `expect_failures` cases for `ocpus` 0 and 1.5, `memory_gb` below `ocpus` and above `64 × ocpus`, and `boot_gb` 46 and 201.

  These cases cover data-model.md Server and contracts/modules.md `modules/server` inputs.
- [X] T024 [P] [US1] Extend `stacks/prod/tests/prod.tftest.hcl`:
  - add `override_data` for the ADs (three), the vault and key lookups, `terraform_remote_state.global` (`zone_ids`) and the image;
  - run `servers_as_planned`;
  - run `over_cores`, `over_memory`, `over_disk` (47 + 154), `boot_too_small` and `bad_ratio`, each with `expect_failures = [var.servers]`;
  - run `raised_limits_allow`;
  - run `third_server_derives`. Here, assert only the server and the NSG membership; the later stories add their own assertions to this run.

  These runs follow contracts/prod-stack-and-ci.md "Prod tests".

### Implementation for User Story 1

- [X] T025 [US1] Write `modules/server/variables.tf` with type, description and validation for every input of contracts/modules.md `modules/server`. Sizes follow data-model.md Servers list.ocpus, Servers list.memory_gb and Servers list.boot_gb. `ssh_public_keys` follows the contract's rule. `tags` must contain `env` and `stack`.
- [X] T026 [US1] Write `modules/server/main.tf`:
  - `data "oci_core_images" "ubuntu_arm"` (research R3 filters, newest first), with a `postcondition` that at least one image exists;
  - `oci_core_instance.this` per data-model.md Server.display_name, Server.shape, Server.image, Server.boot volume, Server.metadata and Server.tags: shape, `shape_config`, `source_details` (image `images[0]`, `boot_volume_size_in_gbs`), `create_vnic_details` (`subnet_id`, `nsg_ids`), `metadata.ssh_authorized_keys` (keys joined by newlines), `agent_config` with Compute Instance Monitoring ENABLED, `is_pv_encryption_in_transit_enabled = true`, tags `merge(var.tags, { role = var.role, managed_by = "terra" })`;
  - `lifecycle.ignore_changes` = data-model.md Server.ignore_changes.
- [X] T027 [US1] Write `modules/server/outputs.tf`: `id`, `private_ip` (`oci_core_instance.this.private_ip`), `name`, `role`. There is no `public_ip`.
- [X] T028 [US1] Create `stacks/prod/servers.tf` with `variable "servers"` (map(object), keyed by role) and prod's two entries as the default. Add:
  - per-entry validations for data-model.md Servers list.key (role), Servers list.ocpus, Servers list.memory_gb, Servers list.boot_gb, Servers list.subnet and Servers list.db_client;
  - the three totals validations that compare with `var.free_ocpus`, `var.free_memory_gb` and `var.free_storage_gb`. Each message names the limit, the total and the variable to raise (research R1).

  Type `routes` per data-model.md Servers list.routes and Route; the values are filled in T055 and T074.
- [X] T029 [P] [US1] Add `free_ocpus`, `free_memory_gb`, `free_storage_gb` and `availability_domain_offset` to `stacks/prod/variables.tf`. Defaults and ranges follow contracts/prod-stack-and-ci.md (data-model.md Servers list "Totals guard"). Descriptions say: raise a limit only after an invoice confirms it (constitution II); the offset is set only by the retry loop.
- [X] T030 [US1] Wire the servers in `stacks/prod/main.tf`:
  - `data "oci_identity_availability_domains"` on the prod compartment;
  - `module "server"` with `for_each = var.servers`, passing:
    - `availability_domain` at index `var.availability_domain_offset % length(ads)`;
    - `subnet_id = module.network.subnet_ids[each.value.subnet]`;
    - `nsg_ids` = `internal`, plus `db-client` when `db_client` (data-model.md Server NSGs);
    - `ssh_public_keys` from `fileset("keys", "*.pub")`;
    - `region`;
    - tags.

  `token_secret_id` and `alarm_topic_id` are wired in T046 and T063. Until then, mark them TODO, or give them `default = null` (not allowed in the final code) so `validate` passes.
- [X] T031 [US1] Add `server_private_ips` and `server_ids` to `stacks/prod/outputs.tf`, and update the header comment (pons reads these; changing them needs a linked pons change).
- [X] T032 [US1] Run `scripts/run-tests.sh` for `modules/server` and `stacks/prod`. T023 and T024 pass.

**Checkpoint**: the servers list, the guard and the server module work under test.

---

## Phase 4: User Story 2 — No server can be reached from the internet (P1)

**Goal**: no public IP, legacy IMDS off, and the static check keeps it so in every stack.

**Independent Test**: tests and TERRA-OCI-008 fail on a public IP or legacy IMDS (quickstart §1
negative checks). The post-apply read-back shows none (quickstart §3 US2).

### Tests for User Story 2

- [X] T033 [P] [US2] Add to `modules/server/tests/server.tftest.hcl`: `create_vnic_details[0].assign_public_ip == false` and `instance_options[0].are_legacy_imds_endpoints_disabled == true` (data-model.md Server.assign_public_ip, Server.legacy IMDS).
- [ ] T034 [P] [US2] Add an instance to `.trivy/fixtures/public-exposure/main.tf` with `assign_public_ip = true` and no `instance_options` block. Add `TERRA-OCI-008` to the ID loop in `.github/workflows/checks.yml`.

### Implementation for User Story 2

- [X] T035 [US2] Per data-model.md Server.assign_public_ip and Server.legacy IMDS: in `oci_core_instance.this` in `modules/server/main.tf`, set `create_vnic_details.assign_public_ip = false` and `skip_source_dest_check = false`, and `instance_options { are_legacy_imds_endpoints_disabled = true }`.
- [ ] T036 [US2] Write `.trivy/checks/instance_hardening.rego` (TERRA-OCI-008, CRITICAL, raw terraform selector, same METADATA layout as `.trivy/checks/no_public_ip.rego`). Deny any `oci_core_instance` whose `create_vnic_details.assign_public_ip` is not literally `false`, or whose `instance_options.are_legacy_imds_endpoints_disabled` is not literally `true`. Document the check in `.trivy/README.md`.

  > **Deviation (implement, 2026-12-08)**: not built. trivy 0.77.0's `terraform-raw` input carries
  > only top-level attributes, with no nested blocks (probed: an `oci_core_instance` shows
  > `compartment_id` only), so no rego check can read `create_vnic_details` or
  > `instance_options`. `.trivy/README.md` already records this limit. The guarantees stay
  > covered: a public IP is impossible because TERRA-OCI-005 requires every subnet to prohibit
  > public IPs on any VNIC, and both settings are asserted by `modules/server/tests` and prod's
  > `servers_as_planned` run. T034 and T037 lapse with T036. Needs the owner's agreement in PR 3.
- [ ] T037 [US2] Run `pre-commit run --all-files` and the checks.yml fixture command locally. TERRA-OCI-008 flags the fixture and passes the repository.

**Checkpoint**: exposure guarantees are proved statically and by test.

---

## Phase 5: User Story 3 — Each server joins its own tunnel, with no credential in its boot data (P1)

**Goal**: one tunnel per server, its token only in the prod vault, read at first boot with the
instance identity.

**Independent Test**: tests show the boot data holds a secret OCID and no token. After apply,
both tunnels are connected, and the boot data read back holds no token (quickstart §3 US3).

### Tests for User Story 3

- [X] T038 [P] [US3] Write `modules/tunnel/tests/tunnel.tftest.hcl` with mock `cloudflare`, `oci` and `random` providers, and `override_resource` for fixed tunnel and secret ids. Cover:
  - the token appears only in `oci_vault_secret.token`, named `server-<role>-tunnel-token`;
  - no output contains the token;
  - the ingress lists every route, then `http_status:404`;
  - every DNS record is a proxied CNAME to `<tunnel_id>.cfargotunnel.com` with ttl 1;
  - a route whose service is not `localhost` is rejected (data-model.md Route.service);
  - a bad label is rejected (data-model.md Route.key (label));
  - a bad `access` value is rejected (data-model.md Route.access).
- [X] T039 [P] [US3] Add to `modules/server/tests/server.tftest.hcl`: the decoded `user_data` contains `token_secret_id` and `region`, and does not contain the mock token string. The only `apt-get install` targets are `python3-venv` and `cloudflared`. There is no `set -x`.
- [X] T040 [P] [US3] Add to `stacks/prod/tests/prod.tftest.hcl`:
  - `no_secret_in_boot_data`: each server's `user_data` holds neither the mock tunnel token nor the mock service-token secret;
  - in `third_server_derives`: a third tunnel and `ssh-<role>` appear.

### Implementation for User Story 3

- [X] T041 [US3] Write `modules/tunnel/variables.tf` per contracts/modules.md `modules/tunnel`. Validate `routes` against data-model.md Route.key (label), Route.service and Route.access. `alert_email` is sensitive.
- [X] T042 [US3] Write the tunnel half of `modules/tunnel/main.tf`, per data-model.md Tunnel and research R4, R6:
  - `random_bytes.secret` (32 bytes, no keepers: rotation is by the `apply.yml` `replace` input, research R5);
  - `cloudflare_zero_trust_tunnel_cloudflared.this` (`name = "<env>-<role>"`, `config_src = "cloudflare"`, `tunnel_secret = random_bytes.secret.base64`);
  - `local.token = base64encode(jsonencode({ a = var.account_id, t = <tunnel id>, s = random_bytes.secret.base64 }))`;
  - `cloudflare_zero_trust_tunnel_cloudflared_config.this`, with one ingress per route (hostname = `<label>.<zone_name>`, or `zone_name` for `@`) and a final `{ service = "http_status:404" }`;
  - `cloudflare_dns_record.this` for each route;
  - `oci_vault_secret.token` (BASE64 content, `prod-vault` and key from `var.vault`, description naming the reader and the runbook entry);
  - the `oci_vault_secret.token` content wrapped in `sensitive(...)`;
  - each DNS record's `comment` set to the tag marker of data-model.md Tunnel (plan.md gate 10).

  Check the v5 attribute names against the registry docs for `~> 5.30`, not v4 examples.
- [X] T043 [US3] Write `modules/tunnel/outputs.tf`: `tunnel_id`, `token_secret_id`, `hostnames` and `public_hostnames` (contracts/modules.md).
- [X] T044 [US3] Write `modules/server/cloud-init.sh.tftpl`, research R5 steps 1–5 exactly:
  - `#!/bin/bash`, `set -euo pipefail`, no `set -x`;
  - a throwaway venv under `/run/terra-boot` with a pinned `oci` SDK version;
  - the Python heredoc with the instance-principal signer and `SecretsClient.get_secret_bundle`;
  - a retry of 10 × 30 s;
  - `/etc/cloudflared/tunnel.env` with mode 0600, then the venv removed;
  - Cloudflare's apt key and repo, then `apt-get install -y cloudflared`;
  - the `cloudflared.service` unit (EnvironmentFile, `--no-autoupdate tunnel run`, `Restart=always`), then `systemctl enable --now cloudflared`.

  The header comment states the one job (constitution VIII) and that the token is never written anywhere else.
- [X] T045 [US3] In `modules/server/main.tf`, set `metadata.user_data = base64encode(templatefile("${path.module}/cloud-init.sh.tftpl", { region = var.region, token_secret_id = var.token_secret_id }))`. No other template variables are allowed (data-model.md Boot data).
- [X] T046 [US3] Wire the tunnels in `stacks/prod/main.tf`:
  - `data "oci_kms_vaults"` / `data "oci_kms_keys"` lookups of `prod-vault` and `prod-secrets-key` (research R4);
  - `data "terraform_remote_state" "global"` (oci backend, bucket `terraform-state`, key `stacks/global/terraform.tfstate`, namespace from a `data "oci_objectstorage_namespace"`, region and profile from variables);
  - `module "tunnel"` with `for_each = var.servers`, its routes being the entry's routes merged with `{ "ssh-${each.key}" = { service = "ssh://localhost:22", access = "people-and-ci" } }`;
  - `token_secret_id = module.tunnel[each.key].token_secret_id` passed to `module "server"`.

  Add `cloudflare_account_id` and `alert_email` (sensitive) to `stacks/prod/variables.tf`, copying global's types and validations.
- [X] T047 [US3] Add a validation in `stacks/prod/servers.tf` that all hostnames across servers are distinct (data-model.md Route "A hostname may appear on only one server"). Add the `duplicate_hostname` failure run to `stacks/prod/tests/prod.tftest.hcl`.
- [X] T048 [US3] Add `tunnel_ids` and `tunnel_token_secret_ids` to `stacks/prod/outputs.tf`. Ids only (FR-025).
- [X] T049 [US3] Run `scripts/run-tests.sh`. T038–T040 pass.

**Checkpoint**: tunnels and boot data are correct under test; the token exists only in the vault.

---

## Phase 6: User Story 4 — The owner and CI reach SSH and the dashboard only through Access (P1)

**Goal**: Access apps for `ssh-app`, `ssh-workers` and `grafana`: owner's email for people, the
service token for CI on the `ssh-*` apps only.

**Independent Test**: tests check the policy attachment per hostname. After apply: SSH as the
owner and with the token works, and an unauthenticated request is refused (quickstart §3 US4).

### Tests for User Story 4

- [X] T050 [P] [US4] Write `modules/access/tests/access.tftest.hcl`:
  - the people policy is `allow` and includes only the given email;
  - the CI policy is `non_identity` and includes only the service token;
  - the client secret appears only in `oci_vault_secret.ci` (`pons-access-ci`), never in an output;
  - a bad duration is rejected (data-model.md Access).
- [X] T051 [P] [US4] Add to `modules/tunnel/tests/tunnel.tftest.hcl`: public routes have no Access app; `people` routes attach only the people policy; `people-and-ci` routes attach both. Every app is `self_hosted`, with its hostname as its only destination.
- [X] T052 [P] [US4] Add `routes_and_access` to `stacks/prod/tests/prod.tftest.hcl`, checking the five hostnames and services of data-model.md Route. Access apps exist exactly for `ssh-app`, `ssh-workers` and `grafana`; the CI policy is only on the two `ssh-*` apps.

### Implementation for User Story 4

- [X] T053 [US4] Write `modules/access/variables.tf`, `main.tf` and `outputs.tf` per contracts/modules.md `modules/access` and data-model.md Access:
  - `cloudflare_zero_trust_access_service_token.ci`, with the duration per data-model.md Access (service token, 8760h);
  - the two reusable `cloudflare_zero_trust_access_policy` (`prod-people`, `prod-ci`);
  - `oci_vault_secret.ci` (`pons-access-ci`, content `{"client_id","client_secret"}` wrapped in `sensitive(...)`);
  - outputs `policy_ids`, `ci_client_id` and `ci_secret_id`.

  The expiry notification is added in T066.
- [X] T054 [US4] Write `modules/tunnel/access.tf`: `cloudflare_zero_trust_access_application.this` for each non-public route. Use `type = "self_hosted"`, `destinations = [{ uri = <hostname> }]`, `session_duration = "24h"`, and `policies` = people (precedence 1), plus ci (precedence 2) when `access = "people-and-ci"`. Add output `access_app_ids` to `modules/tunnel/outputs.tf`.
- [X] T055 [US4] Wire Access in `stacks/prod/main.tf`: `module "access"` (env `prod`, `owner_email = var.alert_email`, vault). Pass `access_policy_ids = module.access.policy_ids` to `module "tunnel"`. Set the `routes` default of `workers` in `stacks/prod/servers.tf` to `grafana` → `http://localhost:3000`, `people` (data-model.md Route table).
- [X] T056 [US4] Add `access_ci_client_id`, `access_ci_secret_id` and `hostnames` to `stacks/prod/outputs.tf`.
- [X] T057 [US4] Run `scripts/run-tests.sh`. T050–T052 pass.

**Checkpoint**: Access is in front of every non-public hostname, under test.

---

## Phase 7: User Story 6 — Nothing runs unwatched (P1)

**Goal**: down, CPU and memory alarms per server; a down alert per tunnel; a paused uptime
monitor per public site; a token-expiry alert; runbook entries for each.

**Independent Test**: tests count 3 alarms per server, 1 tunnel alert per tunnel, and 1 paused
monitor per public site, each with a severity and runbook entry. After apply, a stopped tunnel or
server alerts within 10 minutes (quickstart §3 US6).

### Tests for User Story 6

- [X] T058 [P] [US6] Add to `modules/server/tests/server.tftest.hcl`:
  - three `oci_monitoring_alarm` keyed `down`, `cpu`, `memory`;
  - severities CRITICAL, WARNING, WARNING;
  - each `body` contains `docs/runbook.md#server-down`, `#server-cpu` or `#server-memory`;
  - queries and pending durations per data-model.md "Server alarms";
  - `destinations` = the topic.
- [X] T059 [P] [US6] Add to `modules/tunnel/tests/tunnel.tftest.hcl`: one `cloudflare_notification_policy` with `alert_type = "tunnel_health_event"`, filtered on this tunnel id. Its name carries `CRITICAL` and `tunnel-down`.
- [X] T060 [P] [US6] Write `modules/uptime-monitor/tests/uptime_monitor.tftest.hcl`:
  - one monitor per hostname;
  - `paused == !enabled`;
  - the URL is `https://<host>/`;
  - `check_frequency = 180`;
  - the name carries the severity and `site-down` (data-model.md Site monitor);
  - duplicate hostnames are rejected.
- [X] T061 [P] [US6] Add `monitors_paused` to `stacks/prod/tests/prod.tftest.hcl`: two monitors (apex, staging), paused by default, and unpaused with `sites_monitored = true`. Extend `third_server_derives` with 3 more alarms and 1 tunnel alert.

### Implementation for User Story 6

- [X] T062 [US6] Write `modules/server/alarms.tf`: `oci_monitoring_alarm.this` with `for_each` over `down`, `cpu`, `memory`, as research R10 and data-model.md "Server alarms" specify:
  - `namespace = "oci_computeagent"`;
  - `metric_compartment_id`, `query` and `pending_duration`;
  - `severity`;
  - a `body` naming the severity and runbook anchor;
  - `repeat_notification_duration = "PT2H"` for CRITICAL;
  - `destinations = [var.alarm_topic_id]`;
  - display name `<env>-<role>-<kind>`;
  - tags.

  Add the `alarm_thresholds` input (validated 1–100) and the `alarm_ids` output.
- [X] T063 [US6] Wire the alert topic in `stacks/prod/main.tf`: `module "alerts"` (`../../modules/alert-topic`, name `prod-alerts`, prod compartment, `email = var.alert_email`, tags). Pass `alarm_topic_id = module.alerts.topic_id` to `module "server"`, and remove any temporary default left by T030. Add output `alert_topic_id` to `stacks/prod/outputs.tf`.
- [X] T064 [US6] Add `cloudflare_notification_policy.down` to `modules/tunnel/main.tf`:
  - `alert_type = "tunnel_health_event"`;
  - `filters = { tunnel_id = [id], new_status = ["TUNNEL_STATUS_TYPE_DOWN"] }`;
  - `mechanisms.email = [{ id = var.alert_email }]`;
  - name `[CRITICAL] <env>-<role> tunnel down - runbook tunnel-down`;
  - a description naming `docs/runbook.md#tunnel-down`.

  If the first real plan rejects `new_status`, use the research R11 fallback and note it in research.md.
- [X] T065 [US6] Write `modules/uptime-monitor/variables.tf`, `main.tf` and `outputs.tf` per contracts/modules.md and data-model.md Site monitor.url, Site monitor.type / frequency, Site monitor.paused and Site monitor.name. Use `betteruptime_monitor.this` with `for_each` over the hostnames, `monitor_type = "status"`, `email = true`, `paused = !var.enabled` and `pronounceable_name = "${var.severity} ${var.runbook_entry} ${each.key}"`.
- [X] T066 [US6] Add `cloudflare_notification_policy.token_expiry` (`alert_type = "expiring_service_token_alert"`, email to the owner, name carrying WARNING and `access-token-rotate`) to `modules/access/main.tf`. Give `modules/access` an `alert_email` input, or reuse `owner_email`; keep one email input.
- [X] T067 [US6] Wire the site monitors in `stacks/prod/main.tf`: `module "site_monitors"` with hostnames `flatten([for t in module.tunnel : t.public_hostnames])` and `enabled = var.sites_monitored`. Add `sites_monitored` (bool, default `false`, description citing FR-022) to `stacks/prod/variables.tf`.
- [X] T068 [US6] Add runbook entries to `docs/runbook.md`, each with alert, severity, what it means and what to do, per contracts/prod-stack-and-ci.md "docs/runbook.md":
  - `server-down`;
  - `server-cpu`;
  - `server-memory`;
  - `tunnel-down`;
  - `tunnel-token-rotate`;
  - `access-token-rotate`;
  - `site-down`, which notes that the monitors start paused and the pons brief turns them on with `sites_monitored = true`.
- [X] T069 [US6] Run `scripts/run-tests.sh`. T058–T061 pass.

**Checkpoint**: every server, tunnel and public site has its alerting in the same change.

---

## Phase 8: User Story 8 — Tests prove the guards without touching the cloud (P1)

**Goal**: the full suite and static checks pass, and each deliberate mistake is caught.

**Independent Test**: `scripts/run-tests.sh` and `pre-commit run --all-files` pass. The negative
edits of quickstart §1 each fail.

- [X] T070 [US8] Add a `tags` run to `stacks/prod/tests/prod.tftest.hcl`: every server has `env = prod`, `stack = prod`, `role = <key>` and `managed_by = terra`. Vault secrets, alarms and the topic carry `env`, `stack` and `managed_by` (FR-024, data-model.md Server.tags). Also assert the convention of plan.md gate 10: every `cloudflare_dns_record` comment, every Access app and policy name, every notification policy name or description, and every monitor name carries the marker.
- [ ] T071 [US8] On a scratch branch that is not pushed, make each negative edit of quickstart §1 in turn:
  - `app.ocpus = 2`;
  - `workers.boot_gb = 154`;
  - `assign_public_ip = true`;
  - delete the `role` tag;
  - put a literal token in the template.

  Confirm that each fails `scripts/run-tests.sh` or trivy, record the failing test name for each, and discard the branch. Note the results in the PR description.
- [ ] T072 [US8] Run `pre-commit run --all-files` and `scripts/run-tests.sh` on the full tree. Fix anything found, including READMEs (terraform-docs for `modules/server`, `tunnel`, `access`, `uptime-monitor` and `stacks/prod/README.md`).

**Checkpoint**: P1 stories are complete under test (MVP code done).

---

## Phase 9: User Story 5 — The main and staging sites route to the app server (P2)

**Goal**: `appliedintelligent.com` and `staging.appliedintelligent.com` are public routes on the
app tunnel.

**Independent Test**: tests show both hostnames on the app tunnel, with no Access app. After
apply, a temporary test page answers through both (quickstart §3 US5).

- [X] T073 [P] [US5] Extend `routes_and_access` in `stacks/prod/tests/prod.tftest.hcl`: the apex and `staging` route to `http://localhost:80` on `app` only, with `access = "public"` and no Access application. Assert that the apex record name is exactly `appliedintelligent.com`.
- [X] T074 [US5] Set the `routes` default of `app` in `stacks/prod/servers.tf` to `@` and `staging` → `http://localhost:80`, `public` (data-model.md Route table). Confirm that `modules/tunnel` maps `@` to the zone apex (T042). Run `scripts/run-tests.sh`.

**Checkpoint**: site routes are ready for pons; the monitors for them exist, paused.

---

## Phase 10: User Story 7 — Creation survives the cloud running out of Arm capacity (P2)

**Goal**: for prod, `apply.yml` retries on out-of-capacity across ADs, bounded by the reviewed
counts.

**Independent Test**: the bash table test covers every decision. The availability domain is an
input (quickstart §1, §3 US7).

### Tests for User Story 7

- [X] T075 [P] [US7] Write `scripts/tests/capacity-retry.test.sh`, a plain-bash table of (apply log excerpt, re-plan summary and plan text, reviewed counts) → expected decision (`retry`, `stop`, `apply`). Cover the cases of research R7:
  - a capacity error is retried;
  - any other error stops;
  - a fourth attempt stops;
  - extra adds or changes are refused;
  - an import is refused;
  - a tainted `oci_core_instance` replace is allowed;
  - any other destroy or replace is refused.

  The test fails until T076 exists.
- [X] T076 [P] [US7] Add a test to `modules/server/tests/server.tftest.hcl` showing that `availability_domain` comes from the input. Add a test to `stacks/prod/tests/prod.tftest.hcl` showing that `availability_domain_offset = 1` selects the second AD.

### Implementation for User Story 7

- [X] T077 [US7] Write `scripts/capacity-retry.sh`:
  - a pure `decide` function (used by the test), and a `run` mode for `apply.yml` that takes the root dir, the reviewed counts and the saved plan;
  - the loop of research R7: at most 3 attempts, 600 s apart; re-plan with `-var availability_domain_offset=<n>`, `-input=false -no-color -lock-timeout=5m -out=tfplan`; compare with `scripts/plan-comment.sh` summaries;
  - never `-target`, `-lock=false` or `-auto-approve` on an unsaved plan;
  - the final error shows the capacity error and both summaries.
- [X] T078 [US7] Wire the script into the workflows:
  - `.github/workflows/apply.yml`:
    - `timeout-minutes: 90`;
    - env `BETTERUPTIME_API_TOKEN: ${{ secrets.BETTERUPTIME_API_TOKEN }}`;
    - for `inputs.root == 'prod'`, the `apply` step runs `scripts/capacity-retry.sh run "$ROOT_DIR" "$REVIEWED"`; other roots are unchanged.

    Update the header comment.
  - `.github/workflows/checks.yml`: a step running `bash scripts/tests/capacity-retry.test.sh`.
- [X] T078a [US3] Extend the `replace` handling in `.github/workflows/apply.yml` to allow `prod`, with exactly the two address patterns of contracts/prod-stack-and-ci.md (`apply.yml` section); refuse any other prod address. Add a "Rotating credentials" section to `stacks/prod/README.md`, above the terraform-docs block, with the two inputs, the expected counts, and the follow-up on the server and in pons (constitution VII; research R5, R8).
- [X] T079 [US7] Add a `capacity-retry` entry to `docs/runbook.md`: what the loop did, how to read its log, and what to do when it gives up. Try later, keep the reviewed PR, and do not change the servers list to dodge capacity.

**Checkpoint**: all stories are implemented.

---

## Phase 11: Polish, PR 3 and proofs

**Purpose**: CI secrets, documentation, the PR, the owner's apply and the recorded proofs.

- [X] T080 [P] Add `BETTERUPTIME_API_TOKEN: ${{ secrets.BETTERUPTIME_API_TOKEN }}` to the job env of `.github/workflows/plan.yml` and `.github/workflows/drift.yml`. In drift's failure text, add "an unmanaged tunnel hostname" to the list of plan-error causes.
- [X] T081 [P] Update `CLAUDE.md` "Current state" (spec 004 in code; apply and proofs are owner steps; tunnel tokens are in the vault; prod owns the apex and the tunnel hostnames). Correct the "Planned architecture" handover line: tunnel tokens are now vault secret ids, not outputs.
- [X] T082 [P] Update `terra Infrastructure Repository Build Guide.md`:
  - server module row: no `public_ip`, inputs per contracts/modules.md;
  - "Server module notes": `ignore_changes`;
  - "First boot": token from the vault, `cloudflared` from the env file;
  - "Handover to pons": tunnel token and Access token as vault secret ids;
  - "Out-of-capacity errors": the offset variable;
  - "Monitoring": alarms in the server module.
- [ ] T083 Run `terraform -chdir=stacks/prod plan` locally only if the owner provides plan credentials. Otherwise rely on the PR plan. Open PR 3 titled "Add prod app and workers servers (1 OCPU, 6 GB each) behind Cloudflare Tunnel and Access". The description includes:
  - the monthly cost (0 USD; FR-026, SC-010);
  - the uat exception citation;
  - the Better Stack exception (plan.md Complexity Tracking);
  - the linked pons note (keys and `cloudflared` are owned by pons after first boot; new outputs);
  - the T071 results;
  - the rollback (revert with `allow-destroy`; no data on the servers yet).
- [ ] T084 Review the PR's prod plan comment:
  - about `35 to add, 0 to change, 0 to destroy` (data-model.md Counts);
  - nothing in the network changes, except NSG membership through the VNICs;
  - the `allow-destroy` guard passes;
  - the `BETTERUPTIME_API_TOKEN` refresh works. If a read-only token was supplied (T008), record whether it worked. If it did, drop the exception row in plan.md.
  - every `oci_vault_secret` content shows `(sensitive value)`, and no base64 string of 40 or more characters appears in the comment.

  Report the counts and anything unexpected to the owner.
- [ ] T085 (owner) Merge PR 3 after `checks` passes, apply root `prod` with the reviewed counts, and confirm the `prod-alerts` email subscription.
- [ ] T086 (owner) Run the post-apply proofs of quickstart §3 and record them in `docs/proofs/0004-prod-servers.md`, with dates and outputs, secrets redacted:
  - US1–US7 rows;
  - the spec 003 bastion session test T048 against `prod-app`; if it fails, record the need for the fallback rule in `docs/runbook.md#bastion-break-glass`;
  - every research item marked **verify**: token format, agent metrics, `new_status`, token update in place;
  - each tunnel is HEALTHY within 10 minutes of the apply; if not, follow `tunnel-down` (first-boot section) before anything else;
  - a fresh no-change plan;
  - a green `drift.yml` run for global and prod (SC-008).
- [ ] T087 Mark the spec Status as Implemented in `specs/004-prod-servers/spec.md`, after T086 is recorded.

---

## Dependencies & Execution Order

### Phase dependencies

- **Phase 1 (Setup)**: none. T007 and T008 (owner) are needed before T084, not before coding.
- **Phase 2a (PR 1)**: independent of the prod code. It must be applied (T014) before PR 3's plan
  can refresh Cloudflare objects.
- **Phase 2b (PR 2)**: after T014 (one PR at a time). It must be applied (T022) before PR 3 merges.
- **US1 (Phase 3)**: after Setup. It is the base of every later story (the server module and the
  servers list).
- **US2 (Phase 4)**: after US1 (it hardens the same instance).
- **US3 (Phase 5)**: after US1 (the server needs `token_secret_id`).
- **US4 (Phase 6)**: after US3 (Access apps live in the tunnel module).
- **US6 (Phase 7)**: after US1 (alarms) and US3 (tunnel alert). The monitors need the public
  hostnames from US5 only for real values; the tests use the mock routes.
- **US8 (Phase 8)**: after US1–US4 and US6.
- **US5 (Phase 9)**: after US3 and US4.
- **US7 (Phase 10)**: after US1. The script and test (T075, T077) can start any time.
- **Polish (Phase 11)**: after all stories. T085 needs T014, T022 and the merged PR 3.

### Story dependency graph

```text
Setup ─┬─> US1 ─┬─> US2
       │        ├─> US3 ─┬─> US4 ─┬─> US5
       │        │        └────────┴─> US6 ─> US8 ─> Polish (PR 3 → apply → proofs)
       │        └─> US7 (workflow)
PR1 bootstrap ─> PR2 global ─────────────────────────────> (before PR 3 merges)
```

### Within each story

The tests come first and fail, then the module code, then the stack wiring and outputs, then a
test run.

---

## Parallel Examples

**Setup**: T001, T002, T003, T004 and T006 together (different directories).

**PR 1 and PR 2**: T011 and T012 together; T017, T019 and T020 together, after T016.

**US1**: T023 (module tests) ‖ T024 (stack tests); then T029 ‖ T025.

**US3**: T038 ‖ T039 ‖ T040; then T041 → T042 → T043, while T044 proceeds alongside.

**US4**: T050 ‖ T051 ‖ T052.

**US6**: T058 ‖ T059 ‖ T060 ‖ T061; T062, T064, T065 and T066 touch different files and can
proceed together.

**US7**: T075 ‖ T076 can run alongside US3–US6, because they touch only `scripts/` and test
files.

**Polish**: T080 ‖ T081 ‖ T082.

---

## Implementation Strategy

### MVP

The MVP is PR 1, PR 2, US1–US4, US6 and US8. These are all P1. They give running servers, with
no exposure, joined to their tunnels, reachable through Access and watched. The constitution
forbids shipping servers without alerting (X), so US6 is part of the MVP and does not come later.

### Incremental delivery

1. PR 1 (bootstrap), then the owner applies it.
2. PR 2 (global), then the owner applies it and runs drift.
3. Build PR 3 story by story, with tests green at each checkpoint: US1 → US2 → US3 → US4 → US6 →
   US8 → US5 → US7 → Polish.
4. The owner applies PR 3 and records the proofs (T086).

US5 and US7 are P2, but they ship in the same PR 3:

- US5 is two route entries.
- US7 matters most on the first apply, when the servers are created.

### Notes

- Never commit `*.tfvars`, keys other than public halves, or real tokens. Mock values in tests
  must not look like real tokens (pre-commit `detect-private-key`).
- Check Cloudflare v5 attribute names in the registry docs for the pinned version.
- If a task needs another capability first (for example, a right missing from bootstrap), stop
  and report it rather than widening the scope (constitution, Agent Working Agreements).
