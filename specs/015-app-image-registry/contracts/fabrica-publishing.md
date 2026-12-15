# Contract: publishing (terra → fabrica)

Becomes `docs/fabrica/image-registry.md` in PR 2.

## What fabrica gets

- The owner copies the prod vault secret `registry-publish` (`registry`, `username`, `token`,
  `repository_prefix`) into fabrica's release environment: `release` (`main` only), secrets
  `REGISTRY_USERNAME` and `REGISTRY_TOKEN`, variables `REGISTRY` and `REGISTRY_PREFIX` (named
  2026-12-15). No pons or server identity can read it.
- One repository per app, `<namespace>/fabrica/<app>`, listed in terra's `stacks/prod/registry.tf`. A new
  app is a one-line terra PR, applied before fabrica's first push; a push to an unlisted app is refused.

## What the credential can do

Push versions and move labels in `fabrica/*`. It cannot delete or restore images, create or delete
repositories, make one public, or reach anything else (verify V3: if Oracle cannot refuse deletes, the
proof records it and the owner decides).

## What fabrica must do

1. Publish **single-platform `linux/arm64`** images with no attached attestations or SBOM manifests
   (for buildx: `--platform linux/arm64 --provenance=false --sbom=false`), so every version is one
   manifest (research R9).
2. Give every version a **release label** that is never reused (for example the release number or the
   commit id). Never push different content under an existing release label.
3. Move the **deploy labels** with every deploy and rollback, before or together with pons's deploy:

   | Event | Moves |
   |---|---|
   | deploy X to staging | `staging-previous` to the current `staging` image, then `staging` to X |
   | promote X to prod | `prod-previous` to the current `prod` image, then `prod` to X |
   | roll prod back | `prod` to the `prod-previous` image |

   A version without a deploy label is kept only while it is among the 5 newest or younger than 30 days.
4. Hand pons the **fingerprint** of what to run, not the label.
5. After a rotation (`registry-token-rotate`): the owner replaces the token in fabrica's environment and
   runs one release (or a test push) before the old label is removed.

## Not here

Building images, release numbering, and which environment runs what (fabrica and pons).
