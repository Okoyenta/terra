# Brief 7: Media storage

## Goal
Give apps private, S3-compatible file storage with prod and staging fully separated, 30 days to
recover accidental changes in prod, and no chance of quietly outgrowing the free 20 GB.

## What
- Private buckets `ai-media-prod` (versioning on, old versions deleted after 30 days) and
  `ai-media-staging`, reached privately from the servers.
- **Two storage users**, prod and staging, each limited to its own bucket and created by bootstrap.
  Their S3-style keys go into the prod secret vault for pons, and terra outputs only the secret ids.
- The S3 endpoint and bucket names as outputs.
- A storage alarm at 15 GB.
- Tests: buckets private, prod versioning on, cleanup rule present.
- Checks after apply:
  - the staging key cannot read or write prod
  - the prod key cannot touch staging
  - neither bucket is reachable without a key

**In scope:** everything above.
**Out of scope:** a Cloudflare cache in front of media (deferred until a measured need); backups
(brief 8); app code.
**Open questions:** how bootstrap-created keys reach the prod vault without any stack reading
prod's state. This also touches briefs 1, 4 and 6.

## Why
Files on a server's disk tie requests to one machine. Shared storage lets any server handle any
request. Staging and prod share servers, so separate keys are the only real guarantee that a
staging bug cannot damage prod files. Versioning protects against mistakes, and the cleanup rule
keeps that protection from becoming a bill.

## Prompt for /specify
Provide private file storage for the apps through a standard S3-compatible interface, so app code
stays portable. There is one store for prod and one for staging. Prod and staging each get their
own access key that works only on their own store, so staging can never read, overwrite or delete
prod files even though both run on the same servers. Prod keeps previous versions of changed or
deleted files for 30 days, then removes them automatically, so mistakes are recoverable without
growing storage forever. The access keys are delivered to the configuration tool through the prod
secret store, never by hand. A storage alarm warns at 15 GB of the free 20 GB. Tests and checks
after apply prove the stores are private, that each key is confined to its own store, and that the
cleanup rule exists. A public download cache is out of scope until there is a measured need. The
cost is zero.
