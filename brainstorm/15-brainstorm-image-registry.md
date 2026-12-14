# Brief 15: Private image registry

## Goal
Give our built apps a private home between fabrica, which makes them, and the servers, which run them,
with no way for a server to change an image or for a build to reach a server.

## What
- Private image repositories in Oracle's registry, one per app, under `fabrica/`.
- Two separate identities:
  - **pull**, read-only, delivered to pons through the prod vault
  - **push**, for fabrica's release job only; the owner copies it into fabrica's GitHub environment
- Adding an app is one reviewed line.
- Old images are removed automatically, but never one that prod or staging runs or might roll back to.
- A storage warning, and a runbook entry for growth, for rotating each credential and for recovering a
  deleted image.

**In scope:** everything above, starting with one repository for pons's test image.
**Out of scope:** building images (fabrica); logging servers in and running images (pons brief 7);
third-party images, which come from their own publishers.
**Needed by:** pons brief 7, then fabrica's build step 3.
**Open questions:**
- **The clean-up rule in pons's guide is not safe enough.** It keeps images pulled in the last 90 days.
  A server pulls an image once and can then run it for months, so a stable app's image could be deleted
  while in use, and rebuilding the server would fail. Consider keeping the last several versions of each
  app regardless of age.
- The free storage allowance. pons's guide says 500 GB; confirm it and whether pulls from our own
  servers are free.
- Every bootstrap identity is barred from holding this kind of token today, by design. Both new
  identities need a narrow exception.
- Whether an existing version can be made impossible to overwrite. pons runs the exact image, not the
  label, so this is extra protection.

## Why
GitHub's free plan is too small for private images: pons's guide puts it at 500 MB of storage and 1 GB of
transfer a month. Keeping the two credentials apart matters most. The push one sits in fabrica's CI,
where app code runs, and the pull one sits on the prod servers. If either leaks, it should not give the
other's power.

## Prompt for /specify
Create a private place to store the built images of our apps, so that our app repository can publish them
and our production servers can fetch them. Each app has its own private space, and adding one is a small
reviewed change. Two separate credentials exist: one can only publish, and is given to the app
repository's release job; the other can only fetch, and reaches our server-configuration repository
through the production secret store. Neither can do the other's job or anything else in our account.
Old images are cleaned up automatically, but an image that staging or production is running, or could
roll back to, is never removed, however long ago it was last fetched. The owner is warned before storage
leaves the free allowance. Done means: the publishing credential can publish and is refused elsewhere;
the fetching credential can fetch from a production server and is refused when it tries to publish or
delete; anonymous access is refused; the clean-up rule is shown to keep images in use; and both
credentials can be rotated by following written steps. Building and running images are not part of this.
The expected monthly cost must be stated and should be zero.
