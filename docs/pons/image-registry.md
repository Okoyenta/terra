# Image registry: what terra gives pons

Spec 015 (`specs/015-app-image-registry`). Changing this is a linked change in both repositories (pons
brief 7).

## What terra provides

Secret `pons-registry-fetch` in the production vault, readable by the production `pons` identity only
(not by `pons-uat-dev`, not by any server identity). Its id is the prod output `registry_fetch_secret_id`.

```json
{"registry": "ocir.eu-frankfurt-1.oci.oraclecloud.com", "username": "<namespace>/registry-fetch",
 "token": "…", "repository_prefix": "<namespace>/fabrica/"}
```

Prod outputs: `registry_host`, `registry_repositories` (app → `<namespace>/fabrica/<app>`). The first app
is `pons-test`, for pons's test image.

The login can list and fetch versions in `fabrica/*` and nothing else: it cannot publish, move a label,
delete, or reach anything else in the cloud. Servers reach the registry through the prod service gateway.

## What pons must do

1. Log production servers in with `username` and `token`, the token on standard input
   (`--password-stdin`), never as an argument, and never into a file other than the container runtime's
   own credential store.
2. Run every app by **fingerprint** (`<repository>@sha256:…`), never by a label alone. Labels are for
   people; fingerprints are what runs. fabrica hands pons the fingerprint.
3. Staging and prod use the same secret. uat and dev have no registry login (spec 015 FR-018): a uat run
   stops at the login step.
4. After a rotation ([runbook](../runbook.md#registry-token-rotate)): read the secret again and log every
   production server in again before the owner removes the old label. Running containers are not
   affected; only new fetches need the new token.
5. Third-party images (databases, proxies) come from their own publishers, not from this registry.

## What pons relies on

fabrica moves the deploy labels `prod`, `prod-previous`, `staging` and `staging-previous` with every deploy
and rollback ([../fabrica/image-registry.md](../fabrica/image-registry.md)). The daily clean-up never
removes a version with a deploy label, the newest 5 of each app, or anything younger than 30 days. So
the version a server runs, and the one it would roll back to, survive however long ago they were fetched.
