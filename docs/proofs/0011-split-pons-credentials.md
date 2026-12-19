# Proof: separate pons credentials (spec 011)

Recorded by the owner per `specs/011-split-pons-credentials/quickstart.md`. Times are UTC. Never paste a
token, a secret or a private key here; key fingerprints are fine.

## Before the change (T004)

Login keys accepted by the production servers (`ssh-keygen -lf ~/.ssh/authorized_keys`):

| Server | Date | Fingerprints |
|---|---|---|
| `prod-app` | 2026-12-14 14:47 | `SHA256:BpR50gp7gtzph9CePqauNdUH9QMhqC7xaxxLhW51DEE` (owner), `SHA256:hScry29c1XsEz44NOZDo+62ALNqyt7DJ4iZbtloUjK0` (`pons-ci`) |
| `prod-workers` | 2026-12-14 14:47 | `SHA256:BpR50gp7gtzph9CePqauNdUH9QMhqC7xaxxLhW51DEE` (owner), `SHA256:hScry29c1XsEz44NOZDo+62ALNqyt7DJ4iZbtloUjK0` (`pons-ci`) |

The list was not read before the change; this one is from after #75. Nothing in between could change it:
neither pull request touched `stacks/prod`, the drift check is clean, and the keys are exactly the two in
`stacks/prod/keys`.

## PR 1: cloud identities

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | `bootstrap` plan on the PR | 6 to add, 3 to change, 0 to destroy | #74: 6 to add, 3 to change, 0 to destroy |
| 2 | `apply.yml` root `bootstrap` | the same counts | Run 49295803067 (2026-12-14 13:21, #74 merged as `cb68f3e`): 6 added, 3 changed, 0 destroyed |
| 3 | `scripts/scope-proof.sh pons` (table below) | every row passes | 2026-12-14 13:25: 23 of 23 pass |
| 4 | `scripts/scope-proof.sh pons-uat-dev` (table below) | every row passes | 2026-12-14: 25 of 25 pass |
| 5 | `scope-proof.yml` | every job passes; `uat` and `dev-operator` are refused all 7 production secrets | Run 49296608054 (2026-12-14): both refused all 7. One unrelated row failed, see the note below |

**Note on row 5.** In the `dev-operator` job, "create and delete a suppression on dev-dev-down" was
refused, although this feature does not touch that identity. The likely cause: dev was stopped, so its
standing suppression was in place (`dev-power-stop`, until 2027-03-10), and OCI allows one per alarm.
The job was still green: the step pipes the script into `tee`, which hides its exit code. Fixed by
#77; run 49304437876 is green with 65 cases passing and that one recorded as not run.

### Scope proof: pons

| Case | Expected | Actual | Pass |
|---|---|---|---|
| read pons-media-prod-s3 (prod) | allowed | allowed | yes |
| read pons-media-staging-s3 (prod) | allowed | allowed | yes |
| read pons-r2-backup-prod (prod) | allowed | allowed | yes |
| read pons-r2-backup-staging (prod) | allowed | allowed | yes |
| read pons-access-ci (prod) | allowed | allowed | yes |
| read pons-mysql-admin (prod) | allowed | allowed | yes |
| read pons-betterstack-heartbeat (prod) | allowed | allowed | yes |
| list instances in ai:prod | allowed | allowed | yes |
| list VCNs in ai:prod | allowed | allowed | yes |
| list instances in ai:uat | denied | denied | yes |
| list VCNs in ai:uat | denied | denied | yes |
| list instances in ai:dev | denied | denied | yes |
| list VCNs in ai:dev | denied | denied | yes |
| read dev-dev (tags) | denied | denied | yes |
| read dev-dev's network interface (address) | denied | denied | yes |
| read pons-access-ci (uat) | denied | denied | yes |
| read pons-access-ci (dev) | denied | denied | yes |
| read server-app-tunnel-token (prod) | denied | denied | yes |
| read server-uat-tunnel-token (uat) | denied | denied | yes |
| read server-dev-tunnel-token (dev) | denied | denied | yes |
| list objects in terraform-state | denied | denied | yes |
| list objects in terraform-state-bootstrap | denied | denied | yes |
| list objects in terraform-state-uat | denied | denied | yes |

### Scope proof: pons-uat-dev

| Case | Expected | Actual | Pass |
|---|---|---|---|
| read pons-media-prod-s3 (prod) | denied | denied | yes |
| read pons-media-staging-s3 (prod) | denied | denied | yes |
| read pons-r2-backup-prod (prod) | denied | denied | yes |
| read pons-r2-backup-staging (prod) | denied | denied | yes |
| read pons-access-ci (prod) | denied | denied | yes |
| read pons-mysql-admin (prod) | denied | denied | yes |
| read pons-betterstack-heartbeat (prod) | denied | denied | yes |
| list instances in ai:prod | denied | denied | yes |
| list VCNs in ai:prod | denied | denied | yes |
| list instances in ai:uat | allowed | allowed | yes |
| list VCNs in ai:uat | allowed | allowed | yes |
| list instances in ai:dev | allowed | allowed | yes |
| list VCNs in ai:dev | allowed | allowed | yes |
| read dev-dev's tags | allowed | allowed | yes |
| list dev-dev's network interfaces | allowed | allowed | yes |
| read dev-dev's private address | allowed | allowed | yes |
| read pons-access-ci (uat) | allowed | allowed | yes |
| read pons-access-ci (dev) | allowed | allowed | yes |
| read server-app-tunnel-token (prod) | denied | denied | yes |
| read server-uat-tunnel-token (uat) | denied | denied | yes |
| read server-dev-tunnel-token (dev) | denied | denied | yes |
| list objects in terraform-state | denied | denied | yes |
| list objects in terraform-state-bootstrap | denied | denied | yes |
| list objects in terraform-state-uat | denied | denied | yes |
| rename dev-dev to its own name | denied | denied | yes |

## PR 2: login keys

| # | Check | Expected | Actual |
|---|---|---|---|
| 6 | `dev` plan on the PR | no changes | #75: 0 to add, 0 to change, 0 to destroy |
| 7 | `uat` create from the PR branch | succeeds; `uat-tested` green | Run 49304527047 (2026-12-14, commit `55e8a18`): 21 added; `uat-tested` green |
| 8 | `ssh-uat` with `pons-ci-uat-dev` and the `uat-ci` token, clean `HOME` | a login; exactly 2 keys listed | 14:10: logged in on `uat-uat`; exactly 2 keys, `pons-ci-uat-dev` and the owner's. Token read by `pons-uat-dev` |
| 9 | `ssh-uat` with the owner's key | a login; the same 2 keys | 14:10: logged in; the same 2 keys |
| 10 | `ssh-uat` with `pons-ci` | `Permission denied (publickey)` | 14:10: `Permission denied (publickey)` |
| 11 | `uat` destroy | succeeds | Run 49305498424: instance TERMINATED, no VCN left |
| 12 | `drift.yml` from `main` after the merge | prod and dev clean | Run 49312721820 (#75 merged as `870d468`): global, prod and dev clean |
| 13 | `ssh-app` and `ssh-workers` with `pons-ci-uat-dev`, past the owner's own Access login | `Permission denied (publickey)` on both | 14:47: `Permission denied (publickey)` on both |
| 14 | `ssh-app` and `ssh-workers` with the `uat-ci` token, then the `dev-ci` token, clean `HOME` | refused at the gate, four times | 14:45: 403 all four times. Both tokens pass their own gate (`ssh-uat` and `ssh-dev` answer 530, tunnel down), so they are valid. Checked over HTTPS with the token headers |
| 15 | Login keys of `app` and `workers` | the same as "Before the change" | 14:47: exactly the owner's and `pons-ci` on both; see the note under "Before the change" |
| 16 | Whole-repository private key search | only the two module tests with fake headers | `main` at `870d468`: only those two |

## Open: linked pons work

| # | Check | Expected | Actual |
|---|---|---|---|
| 17 | pons swaps the login key on the running dev server | `pons-ci-uat-dev` logs in on `ssh-dev`; `pons-ci` is refused | 2026-12-14 16:14, by hand with the owner's key (pons has no playbooks yet): replaced in the `ubuntu`, `root` and `opc` key files. `pons-ci-uat-dev` and the owner's key log in on `dev-dev`; `pons-ci` gets `Permission denied (publickey)` |
| 18 | Private halves placed in pons's GitHub environments; laptop copies and OCI profiles deleted | done | 2026-12-14: 6 secrets in each of `staging`, `prod`, `shared`, `uat`, `dev`, none repository-wide; laptop copies and both profiles deleted. From an unmerged branch only `uat` ran, and its two stored keys matched; the other four refused the branch. The keys stored in those four are first used by row 19 |
| 19 | pons's first inventory run with each identity | the expected hosts are listed | 2026-12-16: `pons` listed and logged in to `prod-app` and `prod-workers` from `staging`, `prod` and `shared` (pons runs [49844836655](https://github.com/Okoyenta/pons/actions/runs/49844836655), [49847630452](https://github.com/Okoyenta/pons/actions/runs/49847630452), [49847766325](https://github.com/Okoyenta/pons/actions/runs/49847766325)); `pons-uat-dev` listed and logged in to `dev-dev` ([49869657562](https://github.com/Okoyenta/pons/actions/runs/49869657562)) and was refused prod's servers, token and gateway ([49845212839](https://github.com/Okoyenta/pons/actions/runs/49845212839)). 0 changed. uat had no server; its login is row 20 |
| 20 | pons's first playbook run on uat | succeeds with the uat and dev set | 2026-12-19: pons's `server` workflow set up a new uat, ran again with 0 changes, rebooted it and passed every check with the uat and dev set (pons runs [49989081898](https://github.com/Okoyenta/pons/actions/runs/49989081898), [50536554913](https://github.com/Okoyenta/pons/actions/runs/50536554913)) |
