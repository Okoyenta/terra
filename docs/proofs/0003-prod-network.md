# Proof: prod network applied and clean (spec 003, T044)

Recorded 2026-12-07. All runs from `main` through CI; IDs omitted.

## Apply (PR #15, then PR #16)

| Step | Run | Result |
|---|---|---|
| prod apply, first attempt | apply.yml | 13 added; bastion creation refused (404-NotAuthorizedOrNotFound) |
| bootstrap apply, PR #16: CI apply credential may `read instance-agent-plugins` and `inspect work-requests` (bastion prerequisites) | 47899269210 | 0 added, 1 changed, 0 destroyed |
| prod apply, second attempt | 47899478473 | 5 added (bastion `prodbastion`, 4 NSG rules), 0 changed, 0 destroyed |

## First fresh plan was not empty (drift issue #17)

Drift run 47923483454: `global` clean; `prod` planned 1 replace and 4 creates. Neither was real drift:

1. **Bastion replaced on every plan.** The module sent `bastion_type = "standard"`; OCI stores
   `STANDARD`. Fixed in PR #19 (no live change).
2. **NSG rules seen as deleted.** OCI puts `ListNetworkSecurityGroupSecurityRules` under
   `use network-security-groups`; the read-only plan credential had only `read`, so refresh saw
   all four rules as gone. Fixed in PR #18: `terraform-ci-plan` gains exactly
   `use network-security-groups ... where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'`
   in ai:prod and ai:dev. The same PR fixed `ci-identity`, which would have rewritten the `GROUP`
   inside that permission name.

| Step | Run | Result |
|---|---|---|
| bootstrap apply, PR #18 | 47926282623 | 0 added, 1 changed, 0 destroyed |
| drift check after PR #19 merged | 47926590286 | `global` and `prod` both clean (no changes) |

Issue #17 closed.

T044 is done (FR-020). Still open: T045 (read-back, quickstart §5), T046 (hand-added rule
drift proof), T047 (guard proof on a scratch branch), T048 (bastion session, with the first server).
