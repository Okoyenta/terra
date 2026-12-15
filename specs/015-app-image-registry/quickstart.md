# Quickstart: validating the App Image Registry

**Feature**: [spec.md](./spec.md) | Results go in `docs/proofs/0015-app-image-registry.md` (PR 3).
No step prints a token: tokens are read from the vault into shell variables and passed on standard input.

## Prerequisites

- PR 1 (bootstrap) applied; PR 2 (prod and the clean-up workflow) applied.
- `registry-cleanup` private key in GitHub environment `registry-cleanup`.
- Owner laptop: OCI CLI (owner profile and the `pons` profile), `jq`, `crane`
  (go-containerregistry), `ssh`, `cloudflared`.
- `scripts/registry-proof.sh` (PR 2) runs every case below and prints `case | expected | actual`.

## Offline checks (every PR)

```bash
pre-commit run --all-files
scripts/run-tests.sh                              # modules/registry, bootstrap invariants, prod
bash scripts/tests/registry-cleanup.test.sh       # rule on recorded listings (FR-014)
bash scripts/tests/registry.test.sh               # no token in outputs; redaction; auth tokens only on two identities
```

Expected: all pass. The prod plan for PR 2 adds 1 repository and changes nothing else.

## Proofs (owner, after the applies)

| # | Case | How | Expected | Spec |
|---|---|---|---|---|
| 1 | Publish | `crane push` a tiny arm64 image to `fabrica/pons-test:proof-1` with `registry-publish` | stored; listed with label and fingerprint | US1-1, SC-001 |
| 2 | Unlisted app | push to `fabrica/not-listed` | refused; no repository created; "create on first push" is off | US1-2 |
| 3 | Overwrite release label | push other content as `proof-1` | refused if Oracle can; otherwise recorded (R9) | US1-3 |
| 4 | Move a deploy label | `crane tag … prod` on `proof-1`, then on `proof-2` | label moves; content unchanged | US1-4 |
| 5 | Publisher deletes | `crane delete` by digest; `oci artifacts container image delete` | both refused (V3) | US1-5 |
| 6 | Publisher elsewhere | list a non-`fabrica` repository; `oci` calls with the token | refused / no management access | US1-5, US3-2 |
| 7 | Fetch on prod | on `prod-app` over Access SSH, log in with `pons-registry-fetch` (read with the `pons` profile) and fetch `proof-1` by fingerprint | manifest and a layer downloaded; digest matches | US2-1/2, SC-002 |
| 8 | Fetcher writes | push, tag, delete with `registry-fetch` | all refused | US2-3, SC-002 |
| 9 | Anonymous | list and fetch with no credential | refused | US4, SC-003 |
| 10 | Who reads secrets | `scripts/scope-proof.sh` for `pons`, `pons-uat-dev`, server identities | only `pons` reads `pons-registry-fetch`; none reads `registry-publish` | US3-3/4, SC-005 |
| 11 | Credential types | list each identity's capabilities | auth token only (`registry-*` publish/fetch), API key only (`registry-cleanup`) | US3-1 |
| 12 | Clean-up keeps in-use | push `proof-1` … `proof-8`; label `proof-1` `prod`, `proof-2` `prod-previous`; run the workflow with `min_age_days=0` in dry run, then for real | kept: `proof-1`, `proof-2`, newest 5; deleted: `proof-3` | US5, SC-004 |
| 13 | Storage warning | run the workflow with `warn_gib=0` once | WARNING message arrives through `prod-alerts`; next normal run publishes nothing | US7 |
| 14 | Rotation | follow `registry-token-rotate` for each token; then `SECRET_STAGE=PREVIOUS scripts/registry-proof.sh` | no failed push or fetch during; old token refused after | US8, SC-008 |
| 15 | Add an app | branch adding one entry; read the plan | 1 repository added, nothing else; discard the branch | US6, SC-007 |
| 16 | Removal guard | branch removing `pons-test`; read the plan check | blocked without `allow-destroy` | US6-4 |

## Verify items to record (research.md)

V1 cost report next day; V2 login user name form; V3 publisher delete refused; V4 clean-up identity
refused a push; V5 token sensitivity in plans; V6 registry storage metric exists?; V7 media type in
listings; V8 registry host reached through the service gateway.

## Clean-up after the proof

Delete the `proof-*` versions with the owner's credential; leave the `pons-test` repository for pons.
