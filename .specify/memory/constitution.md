<!--
Sync Impact Report
- Version: 0.0.0 → 1.0.0 (initial ratification)
- Principles added: I–XI (all new)
- Sections added: Technical Constraints, Development Workflow (incl. Agent Working Agreements),
  Governance
- Sources: owner-supplied draft (authoritative), reconciled with the shared rules in
  oci-infra/rules (infra.md, principles.md, README.md). Rules adopted from there:
  - I: `terraform state` subcommands not used; refactors via `moved` / `import` / `removed` blocks
  - II: monthly cost review; free-tier ceiling written down; no synthetic keep-alive load
  - III: NSGs preferred over security lists; no 0.0.0.0/0 on any port
  - VI: no applies from a laptop to global/prod/dev; no -auto-approve on prod, no -lock=false,
    no -target; data-bearing replacement needs explicit agreement and a migration plan;
    rollback path in PR
  - VII: never read/print/commit secrets, state or tfvars; rotate on exposure first
  - X: every alarm names a severity and a runbook entry
  - Workflow: ADRs in docs/adr/; one coherent capability per PR; runbook in DoD;
    state locking proven before first apply; agent working agreements
- Rules deliberately NOT adopted (this constitution overrides them for terra):
  s3 backend + use_lockfile (→ native `oci` backend); public load balancer (→ Tunnel, no LB);
  Bastion as primary admin path (→ Tunnel + Access, Bastion break-glass only);
  `<project>-<env>-<component>` names and Project/Owner/CostCenter tags (→ `<env>-<role>`,
  env/role/stack/managed_by); "one PR never changes prod and uat together" (→ uat is an
  ephemeral test of the same modules); Ansible/Compose/observability stack (→ pons)
- Templates to check: .specify/templates/plan-template.md (Constitution Check gates below),
  .specify/templates/spec-template.md, .specify/templates/tasks-template.md
- Follow-up TODOs:
  - TODO(TUNNEL_TOKEN_IN_USER_DATA): infra.md forbids credentials in cloud-init; this constitution
    places the cloudflared tunnel token there. Recorded below as an accepted exception (VII);
    owner to confirm or move the token to OCI Vault read via instance principal.
-->

# terra Constitution

terra is the Terraform repository of Applied Intelligent. It provisions everything rented from
Oracle Cloud (OCI) and Cloudflare for the prod, uat and dev environments. It stops at the operating
system boundary: software on the servers belongs to `pons`, application code to `fabrica`.

## Core Principles

### I. Infrastructure as Code Only

- Every OCI and Cloudflare resource MUST be defined in this repository. Nothing is created or
  changed by hand in a dashboard; the consoles are read-only.
- A resource found that was created by hand MUST be adopted with an `import` block or deleted; it
  MUST NOT be left unmanaged.
- State MUST NOT be edited by hand, and `terraform state` subcommands (`rm`, `mv`, `push`) MUST NOT
  be used. Refactors use `moved`, `import` and `removed` blocks, so every state change is reviewed
  in a plan.
- A weekly drift check (scheduled `plan` of `global` and `prod`) MUST stay enabled; a non-empty
  plan is treated as an incident.

Rationale: one source of truth is the only way a solo team can rebuild, review and trust its
infrastructure.

### II. Free First, Cost Visible

- All compute MUST use the Ampere A1 shape (`VM.Standard.A1.Flex`) with arm64 images.
- Prod servers MUST fit the free allowance under the strictest reading: 2 cores and 12 GB in total
  across `app` and `workers`, unless the owner has confirmed a larger free allowance on an invoice
  and raised the `free_ocpus` / `free_memory_gb` variables.
- Boot and block volumes across always-on servers MUST stay within 200 GB.
- The prod stack MUST fail its plan (validation or precondition) when servers exceed the free
  limits.
- The tenancy budget (alerts at 1 USD, 50%, 100% and forecast) MUST exist before any server is
  created and MUST NOT be removed.
- Any change that adds or can add spend MUST state the expected monthly cost in the spec and the PR
  description. The first resource to outgrow a free tier MUST be a recorded decision (ADR), not a
  surprise on the invoice.
- Managed free services (MySQL HeatWave Always Free, Object Storage 20 GB, Cloudflare free plans,
  Better Stack free plan) are preferred over self-hosting when they save server resources.
- Cost is reviewed monthly against the budget; an unexplained line item is treated as drift.
- Idle reclamation of free instances is mitigated by real workload (pons), never by synthetic
  keep-alive load created in terra.

Rationale: the company runs on the founder's own money; cost is a design constraint, not an
afterthought.

### III. Zero Public Exposure

- No server MAY have a public IP (`assign_public_ip = false`), including uat and dev.
- No security list or network security group MAY allow inbound traffic from the internet
  (`0.0.0.0/0` or `::/0`) on any port.
- Network security groups are used for per-workload rules; security lists stay minimal and
  subnet-wide.
- Web traffic, SSH and admin tools (Grafana, T3 Code) MUST reach servers only through a Cloudflare
  Tunnel with Cloudflare Access in front of every non-public hostname.
- Outbound traffic MUST leave through the NAT gateway; Oracle services MUST be reached through the
  service gateway.
- Instance metadata service v1 MUST be disabled on every instance.
- Break-glass access is the OCI Bastion service only; terra enables it but creates no standing
  sessions.

Rationale: a server with nothing listening on the internet cannot be attacked from it.

### IV. Environment Isolation

- `global`, `prod`, `uat` and `dev` MUST be separate stacks (separate directories, never
  workspaces) with separate state files.
- Each of prod, uat and dev MUST have its own VCN, its own compartment and no peering to the
  others.
- Dev and uat MUST NOT have any network path to the MySQL DB system, the AI PostgreSQL or prod
  servers.
- Cross-stack reads flow one way only: `global` outputs MAY be read by other stacks; nothing reads
  from `prod`, `uat` or `dev`.
- Prod and staging data MUST be kept in separate storage (separate buckets; separate databases and
  users, created by pons).

Rationale: a mistake in a throwaway or development environment must never be able to reach
production.

### V. Modular by Design

- Stacks MUST only wire modules together; resources live in `modules/`.
- Each module MUST do one job, MUST NOT configure providers, MUST take the environment name as an
  input rather than hardcoding it, and MUST expose its results as outputs.
- Modules MUST NOT depend on data sources that read a sibling module's resources; dependencies pass
  through inputs and outputs.
- Every variable MUST have a `type` and a `description`; values whose mistakes are costly (CIDRs,
  sizes, shapes, limits) MUST have a `validation`.
- The same module MUST be used for the same kind of resource in every stack (uat and dev use the
  prod `network` and `server` modules), so tests on uat exercise prod code.
- Each module MUST have a README generated by `terraform-docs`.
- Adding, removing or resizing a server MUST be a change to the `servers` map only.

Rationale: small, reused modules keep the code reviewable and make every environment behave the
same.

### VI. Change Safety

- Every change MUST arrive by pull request with a `terraform plan` posted for each affected stack.
- Applies to `global`, `prod` and `dev` MUST run in CI inside a GitHub Environment that requires the
  owner's approval. No apply to these stacks runs from a laptop.
- `-auto-approve` MUST NOT be used against prod outside the approved CI job; `-lock=false` and
  `-target` MUST NOT be used to work around a plan problem.
- A plan that destroys or replaces anything in `prod` MUST be blocked unless the PR carries the
  `allow-destroy` label and states why.
- Replacing or deleting a data-bearing resource (database, bucket, storage class, subnet CIDR)
  MUST be agreed explicitly beforehand; a new resource plus a migration is preferred over an
  in-place replacement. The PR MUST state the rollback path.
- Server-level changes (network, firewall, image, cloud-init, server module) MUST be tested on a
  uat server created from the PR branch before merge.
- Data-bearing resources MUST be protected: MySQL deletion protection on, prod media bucket
  versioning on, state bucket versioning on.
- `ignore_changes` MUST be used where the provider would otherwise recreate a live resource for a
  harmless change (instance image, MySQL version and configuration).
- The uat stack MUST be destroyed by the reaper workflow after 3 hours.

Rationale: production is changed only on purpose, with a preview, a test and an approval.

### VII. Secrets and Least Privilege

- No secret MAY appear in code, `*.tfvars`, plan comments or logs. Secrets enter through GitHub
  secrets (`TF_VAR_*`, `OCI_*`) and leave as `sensitive` outputs. `*.tfvars` with real values are
  gitignored; a `*.tfvars.example` documents the shape.
- Every credential MUST have the narrowest scope that works: a dedicated `terraform-ci` OCI user,
  a Cloudflare API token limited to the needed zones and products, an `app-storage` user limited
  to the media buckets, a Cloudflare Access service token for CI only.
- No credential MAY be placed in cloud-init or `user_data` except the server's own Cloudflare
  Tunnel token, which is scoped to one tunnel and revocable (see TODO in the Sync Impact Report).
- The state bucket MUST be private and readable only by the CI user and the owner, because state
  contains secrets.
- Credentials MUST be rotatable without code changes; rotation is documented in the README. A
  credential that is exposed (including in a pushed commit) is rotated first, before anything
  else.

Rationale: a leaked key should open as little as possible, and be easy to replace.

### VIII. Clear Boundaries

- terra owns what is rented: servers, networks, firewalls, managed databases, buckets, DNS,
  tunnels, Access apps, budgets, alarms, outside monitors.
- terra MUST NOT install or configure software beyond cloud-init's single job: installing
  `cloudflared` with the server's tunnel token.
- terra MUST NOT hold app configuration or create databases and users inside MySQL or PostgreSQL;
  that is `pons`.
- Handover to pons happens only through resource tags (`env`, `role`, `stack`,
  `managed_by=terra`) and outputs. pons MUST NOT read terra's state.

Rationale: if it is a resource you rent, it goes in terra; if it is software that runs on it, it
goes in pons.

### IX. Portability

- Prefer open, standard interfaces: S3-compatible API for object storage, standard MySQL and
  PostgreSQL protocols, Docker images, SSH.
- Provider-only features that would tie application code to one vendor (for example HeatWave-only
  vector search) MUST NOT be adopted without an explicit decision recorded as an ADR.
- Moving to another cloud or to an orchestrator later MUST require changing terra and pons, not the
  applications.

Rationale: free tiers and credits change; the company must be able to move.

### X. Observable by Default

- Every resource MUST carry the tags `env`, `role` (where applicable), `stack` and
  `managed_by = "terra"`.
- Creating a resource MUST create its alerting in the same change: a new server gets OCI alarms
  (down, CPU, memory); a new bucket or database gets a storage alarm; a new public hostname gets a
  Better Stack monitor.
- Every alarm MUST carry a severity and name its entry in `docs/runbook.md`.
- The Better Stack heartbeat for Alertmanager MUST exist whenever the monitoring stack does.

Rationale: anything we run, we must know when it breaks, without having to remember to add it
later.

### XI. Simplicity

- Build the smallest thing that meets the spec. No Kubernetes, load balancers or extra environments
  until a measured need exists (for example, about five app servers).
- Scaling follows the documented steps in order: resize servers, add servers to the `servers` map,
  move MySQL to a paid shape, split `workers`, then consider an orchestrator.
- Every addition MUST name the problem it solves in its spec.

Rationale: a solo team's scarcest resource is attention.

## Technical Constraints

| Area | Rule |
|---|---|
| Terraform | Version 1.12 or later, pinned in `.terraform-version`; `.terraform.lock.hcl` committed with `linux_arm64` and `linux_amd64` hashes |
| State | OCI native `oci` backend with locking, bucket `terraform-state`, one key per stack; locking proven (two concurrent plans, second blocks) before the first real apply |
| Providers | `oracle/oci` and `cloudflare/cloudflare` v5, each pinned to a minor version; upgrades in their own PR, at most monthly |
| Compute | `VM.Standard.A1.Flex`, Ubuntu 24.04 aarch64, minimum 47 GB boot volume |
| Networks | prod 10.10.0.0/16, uat 10.20.0.0/16, dev 10.30.0.0/16; private subnets only |
| Database | MySQL HeatWave Always Free (`MySQL.Free`) in prod's data subnet; no `mysql_version` set |
| Storage | OCI Object Storage for app files (`ai-media-prod`, `ai-media-staging`); Cloudflare R2 for backups |
| Ingress | One Cloudflare Tunnel per server; Cloudflare Access on SSH, Grafana and T3 Code hostnames |
| Naming | OCI display names `<env>-<role>`; network pieces `<env>-<kind>`; snake_case variables with units (`memory_gb`) |
| Checks | `terraform fmt -check`, `terraform validate`, `tflint`, `trivy config`, `terraform-docs` in pre-commit and CI |
| Decisions | ADRs in `docs/adr/NNNN-title.md`: context, options, decision, consequences |

## Development Workflow

Work follows Spec Kit: `/speckit.specify` → `/speckit.clarify` → `/speckit.plan` →
`/speckit.tasks` → `/speckit.implement`. One coherent capability per spec and per PR (for example
the network, then compute, then alarms); one apply verified before the next begins.

**Every spec MUST state:** the stacks affected, the resources added or changed, the monthly cost
impact, and whether a uat test is required.

**Constitution Check (gate in every plan):**

1. Defined only in code; no manual steps left behind (I)
2. Uses A1; prod stays within free limits; cost stated (II)
3. No public IP, no inbound internet rule, access via Tunnel and Access (III)
4. Environments stay isolated; no new cross-environment path (IV)
5. Resources in modules; typed and validated variables; module README updated (V)
6. Destroy or replace in prod justified; rollback path stated; uat test planned for server-level
   changes (VI)
7. No secrets in code; least-privilege credentials (VII)
8. Nothing that belongs to pons or fabrica (VIII)
9. No new vendor lock-in without a recorded decision (IX)
10. Tags, alarms and runbook entries included (X)
11. Smallest solution; problem named (XI)

A plan that fails a gate MUST either change or record the exception and its reason in the plan's
Complexity Tracking section.

**Definition of done for every task list:**

- Pre-commit checks pass locally and in CI; `trivy config` shows no new high or critical findings.
- Plan reviewed in the PR; no unexplained changes.
- uat create, pons playbook and destroy completed when the change is server-level.
- Module READMEs regenerated; the build guide updated if behaviour changed; `docs/runbook.md`
  updated if deploy, rollback or recovery changed.
- Outputs pons depends on are unchanged, or the pons change is linked.

### Agent Working Agreements

- `plan` is always allowed; `apply`, `destroy`, `import` against a real backend, or anything else
  that mutates infrastructure MUST NOT run without the owner's explicit approval for that specific
  change, naming the stack and what will change.
- Agents MUST NOT read, print or commit secrets, state files, `*.tfvars`, private keys or
  `.env*` files. If a needed value is missing, ask.
- When summarising a plan, report the resource counts, anything destroyed or replaced, and anything
  unexpected. State plainly what was verified and what was not.
- If a task turns out to need another capability first, stop and say so rather than widening the
  scope.

## Governance

- This constitution overrides other practices in this repository, including the shared rules in
  `oci-infra/rules` where they disagree. Specs, plans and tasks MUST comply.
- Amendments are made by pull request that edits this file, explains the reason, and updates
  dependent templates.
- Versioning follows semantic versioning: MAJOR for removing or redefining a principle, MINOR for
  adding a principle or section, PATCH for wording and clarifications.
- Compliance is reviewed in every plan's Constitution Check and in every PR review.
- Exceptions are allowed only when recorded with their reason and an end date or trigger for
  removal.

**Version**: 1.0.0 | **Ratified**: 2026-12-05 | **Last Amended**: 2026-12-05
