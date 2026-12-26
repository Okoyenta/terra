# Proof 0015: app image registry

Spec 015 (`specs/015-app-image-registry`); steps in its `quickstart.md`. Times are UTC. Tokens are left
out. Empty cells are still to be done.

## Decisions

| Date | Decision | By |
|---|---|---|
| 2026-12-15 | Clean-up by the daily `registry-cleanup.yml` workflow and the delete-only `registry-cleanup` identity, in place of Oracle's console-only retention policy (research R5; spec FR-013) | owner, approved |

## Applies

| # | Root | Expected (add / change / destroy) | Run | Result |
|---|---|---|---|---|
| 1 | `bootstrap` (identities, tokens, secrets, everyday repo rights), #93 | 0 / 19 / 3 / 0 (import / add / change / destroy) | [49633276497](https://github.com/Okoyenta/terra/actions/runs/49633276497), 2026-12-15 19:57 | 19 added, 3 changed, 0 destroyed; tokens shown only as `(known after apply)`. No `registry-cleanup` API key yet (T003) |
| 2 | `prod` (repository `fabrica/pons-test`), #94 | 1 / 0 / 0 | [49641322028](https://github.com/Okoyenta/terra/actions/runs/49641322028), 2026-12-15 | 1 added, 0 changed, 0 destroyed; `is_public = false` |
| 3 | `registry-cleanup.yml`, `dry_run=true` | no deletion | [49645031975](https://github.com/Okoyenta/terra/actions/runs/49645031975), 2026-12-15 | Signed in as `registry-cleanup`; nothing to delete; storage 0.00 GiB (registry and media) of the 16 GiB threshold |
| 4 | `bootstrap`, `registry-cleanup` API key, #95 | 0 / 1 / 1 / 0 | [49643370404](https://github.com/Okoyenta/terra/actions/runs/49643370404) | **Failed**: `400 You can not create ApiKey for this user`; the capability change applied, the key ran in parallel |
| 5 | `bootstrap`, key ordering fix, #96 | 0 / 1 / 0 / 0 | [49644554356](https://github.com/Okoyenta/terra/actions/runs/49644554356) | 1 added; fingerprint matches the local key. `modules/ci-identity` now creates API keys after the capability change (a fix outside spec 015) |
| 6 | `bootstrap`, publisher policy split, #97 | 0 / 0 / 1 / 0 | [49649593760](https://github.com/Okoyenta/terra/actions/runs/49649593760) | 1 changed. Did not fix the publisher's login (research R3, task T046) |
| 7 | `bootstrap`, publishing token rotation, `REGISTRY_PUBLISH_TOKENS = ["1","2"]` | 0 / 1 / 1 / 0 | [49657621272](https://github.com/Okoyenta/terra/actions/runs/49657621272), 2026-12-15 | 1 added (token 2), 1 changed (`registry-publish` secret, version 2). Token 2: `docker login` **Login Succeeded**; token 1 had always been refused. Token 2 copied into fabrica's `release` `REGISTRY_TOKEN`. Token 1 stays until a fabrica push with token 2 succeeds, then `["2"]` and apply (0 / 0 / 1) |
| 8 | `bootstrap`, publisher push without operation exclusions, #110 | 0 / 0 / 1 / 0 | [51946221584](https://github.com/Okoyenta/terra/actions/runs/51946221584), 2026-12-26 | 1 changed. Pushes still refused |
| 9 | `bootstrap`, publisher read and update in one statement, #111 | 0 / 0 / 1 / 0 | [51949399266](https://github.com/Okoyenta/terra/actions/runs/51949399266), 2026-12-26 | 1 changed. Pushes still refused |
| 10 | `bootstrap`, temporary diagnostic, unconditioned `manage repos`, #112 | 0 / 0 / 1 / 0 | [51953596233](https://github.com/Okoyenta/terra/actions/runs/51953596233), 2026-12-26 | 1 changed, 13:32 UTC. The push worked |
| 11 | `bootstrap`, revert of the diagnostic, #114 | 0 / 0 / 1 / 0 | [51955674172](https://github.com/Okoyenta/terra/actions/runs/51955674172), 2026-12-26 | 1 changed, 13:40 UTC. Back to #111's statement |
| 12 | `bootstrap`, publisher push limited by repository name only, #115 | 0 / 0 / 1 / 0 | [51959844183](https://github.com/Okoyenta/terra/actions/runs/51959844183), 2026-12-26 | 1 changed, 14:17 UTC. Pushes work (proofs above) |

## Proofs

| # | What | Expected | Result |
|---|---|---|---|
| 1 | Publish `proof-1` with `registry-publish` | stored; listed with label and fingerprint | **Pass** (2026-12-26 14:19 UTC, after #115): stored, listed with label and fingerprint |
| 2 | Push to `fabrica/not-listed` | refused; no repository created; "create on first push" off | Push refused, no repository created. **The tenancy setting is on** (finding: auto-created repositories land in the root compartment, where the publisher has no rights) |
| 3 | Overwrite release label `proof-1` | refused, or recorded as possible (research R9) | **Recorded as possible**: overwriting `proof-x` succeeded (pons deploys by digest, so a moved label changes nothing that runs) |
| 4 | Move deploy label `prod` from `proof-1` to `proof-2` | label moves; content unchanged | **Pass** |
| 5 | Publisher deletes (registry protocol and Oracle API) | both refused (V3) | **Not refused**: the publisher deleted `proof-x`. Accepted exception (owner's decision, #110 and #115; plan.md Complexity Tracking) |
| 6 | Publisher outside `fabrica/` and on the management interface | refused | **Pass** (push outside `fabrica/` refused) |
| 7 | Fetch `proof-1` by fingerprint on `prod-app` with `pons-registry-fetch` | manifest and a layer downloaded; digest matches | **Pass**: on `prod-app`, the manifest and a layer of `proof-1` fetched by digest with `pons-registry-fetch`; digests match. Registry addresses seen: 147.154.141.197, 147.154.178.110 |
| 8 | Fetcher pushes, tags, deletes | all refused | **Pass** (3 of 3 refused) |
| 9 | Anonymous list and fetch | refused | **Pass** (2 of 2 refused) |
| 10 | `scripts/scope-proof.sh` for `pons`, `pons-uat-dev`, servers | only `pons` reads `pons-registry-fetch`; none reads `registry-publish` | |
| 11 | Credential types of the three identities | auth token; auth token; API key | **Pass** |
| 12 | Clean-up keeps in-use versions | kept `proof-1`, `proof-2` and the newest 5; `proof-3` deleted | **Pass**: `min_age_days=0`, dry run [51960430901](https://github.com/Okoyenta/terra/actions/runs/51960430901), then real run [51967644451](https://github.com/Okoyenta/terra/actions/runs/51967644451): kept `proof-1` (`prod`), `proof-2` (`prod-previous`), `proof-4` to `proof-8` (newest 5) and two unlabelled images younger than 7 days; deleted `proof-3` only (`sha256:79e5382d…`, confirmed gone from the image list) |
| 13 | Storage warning with `warn_gib=0` | one WARNING through `prod-alerts`; none on the next normal run | |
| 14 | Rotate each token; old token after rotation | no failed push or fetch during; old token refused | |
| 15 | Plan of a branch adding one app | 1 repository added, nothing else | |
| 16 | Plan of a branch removing `pons-test` | blocked without `allow-destroy` | |
| 17 | `registry-cleanup.yml` dry run once pons's version files name `pons-test` versions | every digest pons names is kept ("named by pons"), including one older than 30 days and outside the newest 5; pons's `scripts/versions.py --protected` lists the same digests | |

## Run of 2026-12-26 (`scripts/registry-proof.sh`, owner-approved, from the owner's laptop)

Both secrets were read with the owner's profile (no local `pons` profile; proof 10 covers who may read
them). On Windows the script needed `tar --force-local` and `mkdir` without `-m 700`, in a local copy.

The publisher's login succeeded, but every push was refused (`DENIED: ... not authorized`), so nothing
was published and every case that needs a published version is **not proved** by this run: 1, 4, 7
and 12 (and 2, 3, 5, 6, whose "refused" says nothing while all pushes are refused). Cause and fix:
research V3 result; the push statement drops its operation exclusions (owner's decision, plan.md
Complexity Tracking). Valid results of this run:

| Case | Expected | Actual |
|---|---|---|
| 8 fetcher pushes, moves a label, deletes | refused | refused (3 of 3) |
| 9 anonymous list and fetch | refused | refused (2 of 2) |
| 11 credential types | auth token; auth token; API key | as expected |
| 2 tenancy setting "create repository on first push" | false | **true** (research R4 said off by default; the publisher still lacks REPOSITORY_CREATE) |
| V8 registry addresses seen from `prod-app` | recorded | 147.154.141.197, 147.154.178.110 |

Rerun the whole script after the fixed policy is applied.

After #110's bootstrap apply (run 51946221584, 0/1/0) the publisher still could not push (rerun plus
three single-push retries over 13 minutes); both logins listed `fabrica/pons-test`. The push statement
now grants read and update together (research V3, second result).

After #111's bootstrap apply (run 51949399266, 0/1/0) pushes were still refused (rerun, and a retry
5 minutes later). Diagnostic: the push statement is briefly `manage repos in compartment ai:prod`
with no conditions, for one test push, then reverted by the next PR whatever the result.

Result: under #112's grant (apply run 51953596233, 13:32 UTC) the push of `fabrica/pons-test:proof-1`
succeeded at 13:33; #114 reverted it (apply run 51955674172, 13:40). Next: the push statement limited
by `target.repo.name` only.

After #115's bootstrap apply (run 51959844183, 0/1/0, 14:17 UTC) the whole script ran at 14:19: pushes
work; proofs 1, 4, 6, 7, 8, 9 and 11 pass, and 2, 3 and 5 are recorded above. Proof 12 followed with the
clean-up workflow. Proofs 10 and 13 to 16 are still to run.

## Verify items (research.md)

| # | Question | Result | Consequence |
|---|---|---|---|
| V1 | Registry charge in the cost report the day after the first push | | |
| V2 | Login user name form that works | `<namespace>/<user>`: `pons-registry-fetch` and `registry-publish` (token 2) both get `Login Succeeded` (2026-12-15). `<namespace>/Default/<user>`, `.../oracleidentitycloudservice/<user>` and the e-mail forms are not needed | The vault secrets' `username` is right. The publisher's first refusal was its token 1 (T046) |
| V3 | Publisher refused deletes by operation name, and can still push and move labels | **No.** Registry-protocol pushes are refused under any `request.operation` or `request.permission` condition (#110, #111; diagnostic #112); with `target.repo.name` only (#115) pushes and label moves work, and so do deletes | Fallback taken: the publisher can delete versions and, under `fabrica/*`, repositories; owner's decision, plan.md Complexity Tracking |
| V4 | Clean-up identity can delete and is refused a push | | |
| V5 | Is `token` shown as sensitive in the bootstrap plan | On creation the plan shows `(known after apply)`; sensitivity shows only on a change or removal (the first rotation) | None: plan logs are redacted either way (`scripts/tests/registry.test.sh`) |
| V6 | Does Oracle Monitoring expose registry storage | | |
| V7 | Does the image listing show the manifest media type | | |
| V8 | Registry host reached through the service gateway | (on `prod-app`, still to do). From the laptop: the registry's challenge names `https://ocir.eu-frankfurt-1.oci.oraclecloud.com/20180419/docker/token`, the endpoint `registry-proof.sh` uses | |
