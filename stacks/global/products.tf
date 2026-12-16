# Products (spec 016): one entry per product in ../products.yaml, shared with prod. modules/products
# checks each entry and derives every name. Global creates each product's two web app projects with
# their addresses (US2) and accepts its API names as prod's (domains.tf, research R4). Prod routes the
# API names to the app tunnel and owns their monitor.

locals {
  products_zone = "appliedintelligent.com"

  # Cloudflare records and Pages projects have no freeform tags: the records carry the tags as this
  # marker in their comment, as tunnel records do (constitution X). Pages projects cannot carry it at
  # all; the gap is recorded in ../products.yaml and README.md (spec 008 plan gate 10).
  web_app_tag_marker = "managed_by=terra env=prod stack=global role=web-app"

  # One proxied CNAME per web app to its project's real *.pages.dev name (spec 008 research R7). The
  # name is read from the attached domain, so each record is created after its domain (a CNAME first
  # would serve a 522). Merged into the zone through local.generated_records (domains.tf).
  web_app_records = {
    for k in keys(module.products.web_apps) : "cname-${k}" => {
      name    = module.web_apps.projects[k].hostname
      type    = "CNAME"
      content = module.web_apps.projects[k].subdomain
      ttl     = 1
      proxied = true
      comment = local.web_app_tag_marker
    }
  }
}

module "products" {
  source = "../../modules/products"

  products  = yamldecode(file("${path.module}/${var.products_file}"))
  zone_name = local.products_zone
}

# Direct Upload projects <p> and <p>-staging: fabrica deploys them with the Pages token (bootstrap's
# pages_deploy_token); nobody connects a repository. Deleting or replacing one, or its domain, fails
# the plan without the allow-destroy label (plan.yml; research R6).
module "web_apps" {
  source = "../../modules/pages"

  account_id = var.cloudflare_account_id
  sites      = module.products.web_apps
}
