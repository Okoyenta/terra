# Products (spec 016): one entry per product in ../products.yaml, shared with global. modules/products
# checks each entry and derives every name. Prod routes each product's two API names to the app
# server's tunnel, public, to Caddy (main.tf, research R4), and monitors the production API (R7).
# Global owns the web apps and accepts the API names as prod's.

locals {
  # The server whose Caddy serves every product's API (pons dispatches by name; contract P1).
  product_server = "app"
}

module "products" {
  source = "../../modules/products"

  products  = yamldecode(file("${path.module}/${var.products_file}"))
  zone_name = local.zone_name
}
