# Contract: `scripts/scope-proof.sh` for the pons identities

```text
OCI_CLI_PROFILE=<identity's profile> PROOF_OWNER_PROFILE=<owner's profile> \
PROOF_*=… scripts/scope-proof.sh pons|pons-uat-dev
```

Needs the existing `PROOF_*` ids plus `PROOF_UAT_VAULT` and `PROOF_DEV_VAULT`. For these two identities
every id they use and `PROOF_OWNER_PROFILE` are required: a missing one exits 2 rather than skipping cases.

| Case | `pons` | `pons-uat-dev` |
|---|---|---|
| read each of the 7 production secrets in `pons_secret_names` | allowed | refused |
| list instances and VCNs in `ai/prod` | allowed | refused |
| list instances and VCNs in `ai/uat`, and in `ai/dev` | refused | allowed |
| read `dev-dev`'s tags and private address (instance, VNIC attachment, VNIC, subnet) | refused | allowed |
| read `pons-access-ci` in the uat vault, and in the dev vault | refused | allowed |
| read `server-app-tunnel-token` (prod), `server-uat-tunnel-token`, `server-dev-tunnel-token` | refused | refused |
| list each of the three state stores | refused | refused |
| set `dev-dev`'s display name to its current name | not attempted | refused |

- **Refused** passes only if the same command succeeds with the owner's profile **and** the tested
  identity gets a 403 or 404 authorisation error (a 401 is a broken profile and fails the case). The display-name case is the exception: its target is
  shown to exist by a read, so the owner never runs a write.
- The tags and address case passes only if `env`, `role` and `managed_by` are present and the address is
  in 10.30.1.0/24. It works while dev is stopped.
- Values are discarded. Output is the existing markdown table; the exit code is non-zero if any case
  fails.
- Other identities behave as before, except that `uat` and `dev-operator` are refused all 7 production
  secrets instead of 5.
