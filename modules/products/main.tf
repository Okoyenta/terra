# Product addresses (spec 016). No resources and no providers: this module only checks the products
# list (stacks/products.yaml) and derives every name from each product name, so global and prod
# derive them identically (research R1, R3). Per product <p>:
#   web app  <p> (production), <p>-staging (staging)    Pages projects of the same names (global)
#   API      <p>-api, <p>-api-staging                    routes on the app tunnel (prod)
#   monitor  <p>-api only                                constitution X exception (research R9)

locals {
  default_health_path    = "/health"
  default_health_keyword = "\"status\":\"ok\""

  products = {
    for p, v in var.products : p => {
      path    = tostring(try(v.api_health.path, local.default_health_path))
      keyword = tostring(try(v.api_health.keyword, local.default_health_keyword))
    }
  }

  names = {
    for p in keys(local.products) : p => {
      web_production = "${p}.${var.zone_name}"
      web_staging    = "${p}-staging.${var.zone_name}"
      api_production = "${p}-api.${var.zone_name}"
      api_staging    = "${p}-api-staging.${var.zone_name}"
    }
  }

  labels = flatten([for p in keys(local.products) : [p, "${p}-staging", "${p}-api", "${p}-api-staging"]])
}
