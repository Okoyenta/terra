# Image registry: what terra gives fabrica

Spec 015 (`specs/015-app-image-registry`). Changing this is a linked change in terra and fabrica (fabrica
build step 3).

## What terra provides

- One private repository per app, `<namespace>/fabrica/<app>` in `ocir.eu-frankfurt-1.oci.oraclecloud.com`,
  listed in terra's `stacks/prod/registry.tf`. A new app is a one-line terra PR, applied **before**
  fabrica's first push ([runbook](../runbook.md#registry-app-add)). A push to an unlisted app is refused.
- The publishing login: prod vault secret `registry-publish`
  (`{"registry","username","token","repository_prefix"}`). Neither pons nor any server can read it. The
  owner copies it into fabrica's release environment: GitHub environment `release` (`main` only), secrets
  `REGISTRY_USERNAME` and `REGISTRY_TOKEN`, variables `REGISTRY` (the host) and `REGISTRY_PREFIX`
  (`<namespace>/fabrica/`). The release job logs in with
  `echo "$REGISTRY_TOKEN" | docker login "$REGISTRY" -u "$REGISTRY_USERNAME" --password-stdin`.

The login can push versions and move labels in `fabrica/*`. It cannot delete or restore images, create
or delete repositories, make one public, or reach anything else in the cloud. Whether Oracle really
refuses its deletes is research V3, proved in `docs/proofs/0015-app-image-registry.md`.

## What fabrica must do

This is for the apps. The shared repository of hosted sites, `fabrica/sites`, has its own rules for labels:
[hosted-sites.md](hosted-sites.md).

1. Publish **single-platform `linux/arm64`** images with no attached attestations or SBOM manifests
   (buildx: `--platform linux/arm64 --provenance=false --sbom=false`). Every server is arm64, and the
   clean-up keeps unlabelled image parts it cannot identify, so a multi-part image wastes storage.
2. Give every version a **release label** that is never reused (the release number or the commit id).
   Never push different content under an existing release label: Oracle cannot lock labels yet.
3. Move the **deploy labels** with every deploy and rollback, before or together with pons's deploy:

   | Event | Moves |
   |---|---|
   | deploy X to staging | `staging-previous` to the current `staging` image, then `staging` to X |
   | promote X to prod | `prod-previous` to the current `prod` image, then `prod` to X |
   | roll prod back | `prod` to the `prod-previous` image |

   A version without a deploy label is kept only while it is among the 5 newest of its app or younger
   than 30 days. A version that runs without a deploy label can be removed.
4. Hand pons the **fingerprint** (`sha256:…`) of what to run, not the label.
5. Put nothing secret in an image: anyone holding the fetching login can read it.
6. After a rotation ([runbook](../runbook.md#registry-token-rotate)): the owner replaces the token in
   fabrica's environment (`REGISTRY_TOKEN` in `release`), and one release or test push proves it before
   the old token is removed.

## Not terra's

Building images, release numbering, and which environment runs what.
