# Proof: throwaway uat environment (spec 005)

Recorded 2026-12-08. Applies ran from `main` through CI (`apply.yml`, approval by dispatch). Times
are UTC. Secret contents, the account email and keys are left out.

## NAT gateway limit (T001)

The limits listing shows `nat-gateway-count` = 1, scope REGION, in eu-frankfurt-1 (read
2026-12-08). The owner's limit-increase request was not accepted by the console ("service
identifier invalid"), and the owner read OCI's limit as 1 NAT gateway per VCN. The first uat create
settled it: `uat-nat` was created in `uat-vcn` while prod's NAT gateway exists (run 48085291671). No
increase is needed for uat or dev.

## Credentials (PR #33, fix #36; T012)

| Step | Run | Result |
|---|---|---|
| bootstrap apply, PR #33 (uat credential narrowed; everyday, plan and pons rights in ai:uat) | 48074763115 | 0 added, 4 changed, 0 destroyed |
| bootstrap apply, PR #36 (`read vaults` → `use vaults` for terraform-ci in ai:uat) | 48078214454 | 0 added, 1 changed, 0 destroyed |

PR #36 exists because the first global apply could not create the two secrets: creating a secret
needs `use vaults`, not only `read vaults` (`404-NotAuthorizedOrNotFound`).

### Scope proof (run 48079056809, `PROOF_UAT_VAULT` set)

| Identity | Action | Expected | Actual |
|---|---|---|---|
| uat | read terraform-state-uat | allowed | allowed |
| uat | list instances / VCNs in ai:uat | allowed | allowed |
| uat | list secret metadata in ai:uat | allowed | allowed |
| uat | read uat-vault (no vault rights, so no deletion) | denied | denied |
| uat | read server-uat-tunnel-token contents | denied | denied |
| uat | read uat pons-access-ci contents | denied | denied |
| uat | list instances in ai:prod; read terraform-state, terraform-state-bootstrap; create a user | denied | denied |
| everyday | read uat-vault | allowed | allowed |
| everyday | list instances in ai:uat; read terraform-state-uat | denied | denied |
| everyday-plan | read uat-vault | allowed | allowed |
| everyday-plan | read server-uat-tunnel-token contents | denied | denied |
| everyday-plan | list instances in ai:uat; read terraform-state-uat | denied | denied |
| identity, anonymous | read terraform-state-uat | denied | denied |

The workflow's matrix does not include pons, so its uat cases (read uat `pons-access-ci`, not the
tunnel token) are proved on the first pons run against uat.

## Permanent uat pieces in global (PR #34; T021)

| Step | Run | Result |
|---|---|---|
| global apply, first attempt | 48076593828 | 12 of 14 created; both `oci_vault_secret` creates failed (`404-NotAuthorizedOrNotFound`), fixed by #36 |
| global apply after #36 | 48078661342 | 2 added, 0 changed, 0 destroyed |
| drift (global and prod, `-detailed-exitcode`) | 48079047516 | both no changes |

Created: the uat tunnel and its config, `ssh-uat` CNAME, Access application, `uat-people` and
`uat-ci` policies, `uat-ci` service token and its expiry notification, the tunnel-down
notification (disabled), `uat-alerts` topic and email subscription, and the secrets
`server-uat-tunnel-token` and `pons-access-ci` in `uat-vault`.

The owner confirmed the `uat-alerts` subscription email on 2026-12-08.

## GitHub environment `uat` (T033)

The environment `uat` has existed since 2026-12-07 (spec 001): all branches, no reviewer. Its secrets
are only `OCI_USER_OCID`, `OCI_FINGERPRINT`, `OCI_PRIVATE_KEY`, `OCI_TENANCY_OCID`, `OCI_REGION`
and `OCI_NAMESPACE` (the terraform-uat credential and the backend config). The repository has no
repository-level secrets. The uat plan on PR #35 (run 48080391189) used it:
`0 to import, 21 to add, 0 to change, 0 to destroy`, with every lookup by name resolved.

## Real runs (T060)

| # | Step | Run | Result |
|---|---|---|---|
| — | First create from `main` | 48083953341 | stopped before planning: the runners have no OCI CLI, and the empty `ai/uat` lookup did not fail; nothing created. Fixed by #37 |
| 1 | Create from the PR #37 branch (no approval click) | 48085291671 | `21 added`; attempt 1, no capacity retry; `uat-nat` created; commit marked `uat-tested` = success |
| — | Read-back (OCI CLI) | — | `uat-uat` RUNNING, `VM.Standard.A1.Flex`; `uat-vcn` 10.20.0.0/16; created 14:47 UTC |
| 2 | Owner SSH to `ssh-uat.appliedintelligent.com` through `cloudflared access` after email login | — | shell on `uat-uat`, Ubuntu 24.04.5 aarch64, private address 10.20.1.85 only, 50 GB boot disk. The server read its tunnel token from the vault at first boot, and the tunnel left through `uat-nat` |
| 3, 4 | CI SSH with the `uat-ci` token; pons playbook | — | **deferred**: pons is not built yet. Run on the first uat after pons exists; it also proves pons reads the uat `pons-access-ci` |
| — | Second create from `main` (before #37) | 48088744339 | failed on the missing OCI CLI, not counted |
| 5 | Second create from `main` while the uat exists | 48089007964 | refused, nothing changed: "A uat already exists (branch 005-uat-oci-cli, commit b8a5fc8, created 2026-12-08T14:47:09Z); the reaper destroys it after 2026-12-08T17:47:09Z. Run destroy first." |
| 6 | Destroy from `main` | 48089381153 | checked out b8a5fc8, the commit that created the uat; `21 destroyed`; "ai/uat holds no VCN or instance". The summary said "Destroyed 32 resources" because it counted data sources; fixed to count managed resources only |
| — | Read-back after destroy | — | `uat-uat` TERMINATED; global's `server-uat-tunnel-token`, `pons-access-ci` and `uat-alerts` still ACTIVE |

Still to prove: the reaper removing a uat older than 3 hours, the uat alarms on `uat-alerts`, and
pons over the `uat-ci` token. Cost: 0 USD (within the 4-core, 24 GB and 200 GB allowance).
