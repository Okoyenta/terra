# Cloudflare Pages projects for the company site and blogs, each on its custom domain (spec 008).
# Direct Upload only: no `source` block, so deploys come only from fabrica's CI with the
# site-deploy token, and a project can never be switched to a dashboard Git connection (FR-013;
# research R6). The DNS record for each domain is the calling stack's (global's module.dns).
#
# Drift (research R6, verify): build_config and deployment_configs are left unset because fabrica
# builds in its own CI. If the first re-plan after apply is not empty, the fallback is
# `lifecycle { ignore_changes = [build_config, deployment_configs] }` here, recorded in plan.md
# Complexity Tracking. Never ignore `source`: a Git connection made by hand must show as drift.

resource "cloudflare_pages_project" "this" {
  for_each = var.sites

  account_id        = var.account_id
  name              = each.key
  production_branch = each.value.production_branch
}

# Attached before the record exists: a CNAME to *.pages.dev without its domain on the project
# gives a 522 (research R7). The caller's record reads hostname from this resource's output, so
# Terraform creates the domain first.
resource "cloudflare_pages_domain" "this" {
  for_each = var.sites

  account_id   = var.account_id
  project_name = cloudflare_pages_project.this[each.key].name
  name         = each.value.hostname
}
