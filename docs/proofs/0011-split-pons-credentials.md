# Proof: separate pons credentials (spec 011)

Recorded by the owner per `specs/011-split-pons-credentials/quickstart.md`. Times are UTC. Never paste a
token, a secret or a private key here; key fingerprints are fine.

## Before the change (T004)

Login keys accepted by the production servers (`ssh-keygen -lf ~/.ssh/authorized_keys`):

| Server | Date | Fingerprints |
|---|---|---|
| `prod-app` | | |
| `prod-workers` | | |

## PR 1: cloud identities

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | `bootstrap` plan on the PR | 6 to add, 3 to change, 0 to destroy | |
| 2 | `apply.yml` root `bootstrap` | the same counts | |
| 3 | `scripts/scope-proof.sh pons` (table below) | every row passes | |
| 4 | `scripts/scope-proof.sh pons-uat-dev` (table below) | every row passes | |
| 5 | `scope-proof.yml` | every job passes; `uat` and `dev-operator` are refused all 7 production secrets | |

## PR 2: login keys

| # | Check | Expected | Actual |
|---|---|---|---|
| 6 | `dev` plan on the PR | no changes | |
| 7 | `uat` create from the PR branch | succeeds; `uat-tested` green | |
| 8 | `ssh-uat` with `pons-ci-uat-dev` and the `uat-ci` token, clean `HOME` | a login; exactly 2 keys listed | |
| 9 | `ssh-uat` with the owner's key | a login; the same 2 keys | |
| 10 | `ssh-uat` with `pons-ci` | `Permission denied (publickey)` | |
| 11 | `uat` destroy | succeeds | |
| 12 | `drift.yml` from `main` after the merge | prod and dev clean | |
| 13 | `ssh-app` and `ssh-workers` with `pons-ci-uat-dev`, past the owner's own Access login | `Permission denied (publickey)` on both | |
| 14 | `ssh-app` and `ssh-workers` with the `uat-ci` token, then the `dev-ci` token, clean `HOME` | refused at the gate, four times | |
| 15 | Login keys of `app` and `workers` | the same as "Before the change" | |
| 16 | Whole-repository private key search | only the two module tests with fake headers | |

## Open: linked pons work

| # | Check | Expected | Actual |
|---|---|---|---|
| 17 | pons swaps the login key on the running dev server | `pons-ci-uat-dev` logs in on `ssh-dev`; `pons-ci` is refused | **open** |
| 18 | Private halves placed in pons's GitHub environments; laptop copies and OCI profiles deleted | done | **open** |
| 19 | pons's first inventory run with each identity | the expected hosts are listed | **open** |
| 20 | pons's first playbook run on uat | succeeds with the uat and dev set | **open** |
