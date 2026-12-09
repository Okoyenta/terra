# Proof: prod media storage (spec 007)

To be recorded by the owner after each apply (tasks T010, T046, T047). Applies run from `main`
through CI. Times are UTC. No key appears here: `scripts/media-proof.sh` reads both S3 keys from the
prod vault into memory only and prints cases and results, never values.

## Part 1: bootstrap (PR 1; T009, T010)

| Step | Run | Expected | Actual |
|---|---|---|---|
| bootstrap apply: `prod-objectstorage-lifecycle-policy` added; `app-storage-prod-policy` changed in place | 48318511692 | 1 added, 1 changed, 0 destroyed | 1 added, 1 changed, 0 destroyed (#47, merged as `f7070fb`) |
| OCI accepted `request.permission != 'OBJECT_VERSION_DELETE'` (research R4 verify; else the explicit permission list) | 48318511692 | accepted | accepted (the apply succeeded with it); refusal itself is proved by `media-proof.sh` in part 2 |
| uat create and destroy from #47's head `801aac0` (the module README provider bump touched `modules/server/` and `modules/network/`, so the gate called it server-level) | 48317019985, 48317702214 | create succeeds; destroy removes all | 21 added; 21 destroyed |

## Part 2: prod (PR 2; T045, T046)

| # | Check (quickstart.md §4) | Expected | Actual |
|---|---|---|---|
| 0 | `oci os bucket get` for both names before the apply (T045) | 404 for both | |
| 1 | `apply.yml` root `prod` | 5 added, 0 changed, 0 destroyed | Run 48320159736: 3 added (both buckets, the alarm); both lifecycle policies refused (`400-InsufficientServicePermissions`). After #49 and bootstrap run 48322527725 (1 changed), run 48322833961: 2 added. Total 5 added. |
| 2 | `oci os bucket get -bn ai-media-prod` | `NoPublicAccess`, `versioning: Enabled`, `Standard`, auto-tiering `Disabled`, tags | 2026-12-10: as expected; events off; tags `env=prod`, `stack=prod`, `role=media`, `serves=prod`, `managed_by=terra` |
| 3 | `oci os bucket get -bn ai-media-staging` | `NoPublicAccess`, `versioning: Disabled`, `Standard`, auto-tiering `Disabled`, tags | 2026-12-10: as expected; events off; tags as prod with `serves=staging` |
| 4 | `oci os object-lifecycle-policy get` for both | prod: `previous-object-versions DELETE 30 DAYS` and `multipart-uploads ABORT 7 DAYS`; staging: the abort rule only | 2026-12-10: as expected, all rules enabled |
| 5 | Route table of prod's app subnet (spec FR-005) | Oracle services through the service gateway; no internet gateway | 2026-12-10: `prod-app` and `prod-data` route Oracle services through the service gateway and `0.0.0.0/0` through the NAT gateway; no internet gateway in `ai/prod` |
| 6 | `PONS_PROFILE=<pons> scripts/media-proof.sh` (paste its table below) | every row passes; no key on screen | 2026-12-09 16:37 UTC, run with the owner's `DEFAULT` profile (pons has no OCI profile yet): 34/34 pass, no key printed. pons's own read of the keys is proved when pons exists |
| 7 | `scope-proof.yml`: anonymous rows for `ai-media-prod` and `ai-media-staging` | denied | Run 48343647672: denied, denied (all six identities' jobs passed) |
| 8 | `scope-proof.yml`: `uat` and `dev-operator` rows reading `pons-media-prod-s3` and `pons-media-staging-s3` | denied | Run 48343647672: all four denied |
| 9 | Next prod plan (or `drift.yml`) | no changes | `drift.yml` run 48343659455: prod and global plan exit code 0 (no changes) |
| 10 | `oci monitoring alarm list`: `prod-media-storage` | WARNING, `StoredBytes[1h].grouping().sum() > 16106127360`, destination `prod-alerts` | 2026-12-10: as expected; active and enabled; its one destination is `prod-alerts` |

### media-proof.sh output

First runs on Windows found two script faults, fixed in this PR: `` from the Windows OCI CLI
broke `base64 -d`, and `AWS_PROFILE=""` made the aws CLI look for a profile named "". The
restore case then showed that OCI refuses `CopyObject` onto the same name unless the metadata is
replaced (`InvalidArgument`); the proof and runbook `media-restore` now use
`MetadataDirective=REPLACE`. Final run:

### Media proof (20261209T163725Z)

| Case | Expected | Actual | Pass |
|---|---|---|---|
| pons-media-prod-s3 names bucket ai-media-prod | yes | yes | yes |
| pons-media-prod-s3 names the prod endpoint | yes | yes | yes |
| pons-media-staging-s3 names bucket ai-media-staging | yes | yes | yes |
| pons-media-staging-s3 names the prod endpoint | yes | yes | yes |
| ai-media-prod access | NoPublicAccess | NoPublicAccess | yes |
| ai-media-staging access | NoPublicAccess | NoPublicAccess | yes |
| ai-media-prod versioning | Enabled | Enabled | yes |
| ai-media-staging versioning | Disabled | Disabled | yes |
| ai-media-prod rules | multipart-uploads ABORT 7 DAYS true;previous-object-versions DELETE 30 DAYS true; | multipart-uploads ABORT 7 DAYS true;previous-object-versions DELETE 30 DAYS true; | yes |
| ai-media-staging rules | multipart-uploads ABORT 7 DAYS true; | multipart-uploads ABORT 7 DAYS true; | yes |
| prod key: list ai-media-prod | allowed | allowed | yes |
| prod key: put to ai-media-prod | allowed | allowed | yes |
| prod key: get from ai-media-prod | allowed | allowed | yes |
| prod key: delete from ai-media-prod | allowed | allowed | yes |
| prod key: list ai-media-staging | denied | denied | yes |
| prod key: get from ai-media-staging | denied | denied | yes |
| prod key: put to ai-media-staging | denied | denied | yes |
| prod key: delete from ai-media-staging | denied | denied | yes |
| prod key: set the ACL of ai-media-prod | denied or not offered | denied or not offered | yes |
| staging key: list ai-media-staging | allowed | allowed | yes |
| staging key: put to ai-media-staging | allowed | allowed | yes |
| staging key: get from ai-media-staging | allowed | allowed | yes |
| staging key: delete from ai-media-staging | allowed | allowed | yes |
| staging key: list ai-media-prod | denied | denied | yes |
| staging key: get from ai-media-prod | denied | denied | yes |
| staging key: put to ai-media-prod | denied | denied | yes |
| staging key: delete from ai-media-prod | denied | denied | yes |
| staging key: set the ACL of ai-media-staging | denied or not offered | denied or not offered | yes |
| prod key: change versioning of ai-media-prod (to its current value) | denied | denied | yes |
| prod key: delete the current file | allowed | allowed | yes |
| prod: both earlier versions kept after overwrite and delete | yes | yes | yes |
| prod key: restore v1 by copy | allowed | allowed | yes |
| prod: restored file has v1's content | yes | yes | yes |
| prod key: delete previous version v1 | denied | denied | yes |

The proof's previous versions under proof/ in ai-media-prod expire through the 30-day rule (day-32 check).

Verify items settled at the apply (research R3, R4, R6, R7): record each one's outcome, and any
fallback taken with its follow-up PR.

| Item | Outcome |
|---|---|
| R3 staging's `versioning` reads back `Disabled` and the next plan is empty | Both hold (rows 3 and 9); no fallback needed |
| R4 the prod key's version-delete exclusion accepted, and refused in the proof | Accepted at apply; the proof's delete of previous version v1 was denied |
| R6 the bucket-scoped lifecycle service policy accepted | Refused. Fallback taken in #49: `manage object-family in compartment ai:prod`; accepted |
| R7 the alarm's summed value matches both buckets' `approximateSize` (with versions) | |
| R10 ACL case: denied or `NotImplemented` | Denied or not offered, for both keys |

## Part 3: later

| Check | When | Expected | Actual |
|---|---|---|---|
| `oci os object list-object-versions -bn ai-media-prod --prefix proof/` (T047) | day 32 after the proof | the proof's previous versions are gone (SC-004) | |
| R7 metric comparison after real data | a few hours after the proof | the alarm query's value equals the summed sizes | |
