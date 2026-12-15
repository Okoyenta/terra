# Contract: rotating the registry credentials

Becomes runbook entry `registry-token-rotate` in PR 2. Same pattern as `alert-mail-rotate` (spec 012 R8).
Variables: `REGISTRY_PUBLISH_TOKENS`, `REGISTRY_FETCH_TOKENS` (repository variables, unset = `["1"]`;
never delete one once set; never reuse a label).

## Routine (yearly, or when `key_inventory` shows a rotate-by date)

| Step | Who | Publishing token | Fetching token |
|---|---|---|---|
| 1 | owner | set `REGISTRY_PUBLISH_TOKENS` to `["1","2"]` | set `REGISTRY_FETCH_TOKENS` to `["1","2"]` |
| 2 | owner | bootstrap PR plan shows 1 token added, the secret updated in place; approve the apply | same |
| 3 | owner / pons | copy the new `registry-publish` into fabrica; run one release or test push | pons re-reads `pons-registry-fetch` and logs every production server in |
| 4 | owner | prove: a push with the new token works | prove: a fetch on `prod-app` with the new token works |
| 5 | owner | set `["2"]`; apply; the old token is deleted | same |
| 6 | owner | prove the old token is refused (`SECRET_STAGE=PREVIOUS scripts/registry-proof.sh`) | same |

No code changes; the secret keeps its name and id. Nothing fails between steps 2 and 5.

## After a suspected leak

Set the variable straight to a new single label (for example `["1"]` → `["2"]`) and apply: the old token
is deleted and the new one created in one apply. Until step 3 is done:

- publishing token: fabrica's releases fail; running services are unaffected.
- fetching token: servers cannot fetch new versions (a deploy or a server rebuild fails); running
  containers keep running.

Then check the registry for versions fabrica did not publish (publishing leak) and review the audit log
for the old token's use.

## The clean-up identity's API key

`registry-cleanup` uses an API key like the other CI identities: runbook `login-key-rotate`.
