# Runbook

Every alarm names its entry here (constitution X). Each entry: what fired, severity, what to do.

## state-store-growth

- **Alarm**: `<bucket>-storage` (`terraform-state`, `terraform-state-bootstrap`,
  `terraform-state-uat`), severity **WARNING**, topic `bootstrap-alerts`.
- **Means**: a state store holds more than 1 GiB. State is a few KB per stack, so growth means
  something unexpected was written (or many versions accumulated).
- **Do**:
  1. List objects and versions: `oci os object list -bn <bucket> --all` and
     `oci os object list-object-versions -bn <bucket> --all`.
  2. Anything that is not `*.tfstate` or `*.lock` is unexpected: find who wrote it in OCI Audit
     (event `PutObject`, filter on the bucket) and treat an unknown writer as a key exposure
     (see `key-exposure`).
  3. If old versions are the cause, delete versions older than 90 days by hand after checking the
     current version is valid; record it in the PR that changes nothing else.

## lock-stuck

- **Means**: a plan or apply fails with `Error acquiring the state lock` and no run is active.
- **Do**:
  1. Confirm in GitHub Actions and on your laptop that no run for that root is in progress.
  2. Read the lock holder and id from the error message.
  3. `terraform -chdir=<root> force-unlock <lock-id>` with the root's credential.
  4. Never use `-lock=false` (constitution VI).

## state-restore

- **Means**: a state object was overwritten or deleted by mistake.
- **Do**:
  1. `oci os object list-object-versions -bn <bucket> --prefix <key>` and pick the last good
     version (by time and size).
  2. `oci os object get -bn <bucket> --name <key> --version-id <id> --file restored.tfstate`
     to a temporary place, then `oci os object copy` / `put` it back as the current version.
     Restoring a whole object version is not a hand edit of state.
  3. Run `plan` for the root; it must show no unexpected changes. Delete the local copy.

## vault-deletion

- **Means**: a vault (or a secret) was scheduled for deletion. OCI waits at least 7 days.
- **Do**: `oci kms management vault cancel-deletion --vault-id <id>` (or
  `oci vault secret cancel-secret-deletion --secret-id <id>`), then find the change that
  scheduled it and revert it through a PR.

## key-exposure

- **Severity**: **CRITICAL**. A key or token may have been seen by someone else (pushed in a
  commit, printed in a log, laptop lost).
- **Do, in this order** (constitution VII: rotate first, before anything else):
  1. Rotate the key using the table in the root `README.md` ("Rotating keys").
  2. Check OCI Audit (and Cloudflare's audit log for tokens) for use of the old key since the
     suspected exposure.
  3. If it was pushed in a commit, the rotation is the fix; history rewriting is optional and
     does not replace rotation.
  4. Record what happened, when, and what was rotated in a short incident note in the PR.
