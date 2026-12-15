# Private repositories for fabrica's app images in Oracle Container Registry (spec 015). One per app,
# named fabrica/<app>; fabrica publishes and pons fetches with bootstrap's two tokens, whose rights
# match /fabrica*/ (bootstrap/identities.tf). Nothing here is public, and nothing creates a
# repository on push: Oracle's "create on first push" stays off and the publishing identity has no
# create right (research R4). Old images are removed by registry-cleanup.yml, not by Oracle's
# console-only retention policy (research R5).

locals {
  tags = merge(var.tags, { env = var.env, role = "registry", managed_by = "terra" })
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.compartment_id
}

resource "oci_artifacts_container_repository" "this" {
  for_each = var.apps

  compartment_id = var.compartment_id
  # Changing the name replaces the repository and its images: the prod allow-destroy guard catches it.
  display_name = "fabrica/${each.key}"

  # Fixed (spec 015 FR-004, research R9).
  is_public    = false
  is_immutable = false

  readme {
    format  = "TEXT_MARKDOWN"
    content = <<-MD
      ${each.value.description}

      Published by fabrica's release job; fetched by production servers through pons, **by fingerprint**
      (`@sha256:…`), never by label alone. Deploy labels `prod`, `prod-previous`, `staging` and
      `staging-previous` keep a version from the daily clean-up. Managed by terra (spec 015).
    MD
  }

  freeform_tags = merge(local.tags, { app = each.key })
}
