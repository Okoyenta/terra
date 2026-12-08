# Proof: throwaway uat environment (spec 005)

Recorded 2026-12-08. Applies ran from `main` through CI (`apply.yml`, approval by dispatch). Times
are UTC. Secret contents, the account email and keys are left out.

## NAT gateway limit (T001)

The limits listing shows `nat-gateway-count` = 1, scope REGION, in eu-frankfurt-1 (read
2026-12-08). The owner's limit-increase request was not accepted by the console ("service
identifier invalid"), and the owner reads OCI's limit as 1 NAT gateway per VCN. No request is
filed: the first uat create is the test. If it fails on the NAT gateway, runbook `uat-nat-limit`.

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

To do after PR #35 merges and the `uat` GitHub environment exists (T033): quickstart.md "Real runs".
