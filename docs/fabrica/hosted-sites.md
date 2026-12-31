# Hosted sites: what terra gives fabrica

Spec 017 (`specs/017-sites-any-domain`), for pons brief 9. Changing this is a linked change in both
repositories.

One private repository, `<namespace>/fabrica/sites`, holds the images of every hosted site that runs as a
program. The publishing login fabrica already has works on it; there is no new credential.

| # | Contract |
|---|---|
| F1 | Publish single-platform `linux/arm64` images, as for apps ([image-registry.md](image-registry.md)). |
| F2 | Label each image with the site and its version, such as `blog-1.4`, and never reuse a label. The deploy labels (`prod`, `staging`, ...) are not used here: many sites share the repository. |
| F3 | Hand pons the fingerprint (`sha256:...`), not the label. |
| F4 | Nothing here is cleaned up yet, so keep images small: registry and media share a free 20 GiB, with a warning at 16. |
| F5 | Static sites: the workflow `hosted-sites`, started by pons, makes and deletes the Pages projects named `site-*`, and touches no other project. It uses bootstrap's `pages_deploy_token`, which the owner copies into fabrica's environment `hosted-sites`. That token can reach every Pages project, so code of a hosted site never runs in the job that holds it. |
