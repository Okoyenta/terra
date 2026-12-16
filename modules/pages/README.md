# pages

Cloudflare Pages projects for the company site and the blogs, each with its custom domain (spec
008). Projects are Direct Upload only: no `source` block, so deploys come only from fabrica's CI
with the site-deploy token, and no repository can be connected in the dashboard. The calling stack
creates each domain's proxied CNAME from the `projects` output. The output's hostname is read from
the attached domain, so the record is created after the domain, which avoids a 522.

The site-deploy token is Pages-only, not deploy-only: Cloudflare offers no per-project or
deploy-only scope, so it can change or delete any Pages project in the account. That gap is
accepted (spec 008 Clarifications Q3). Pages projects take no tags (FR-019).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | >= 5.30 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_pages_domain.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/pages_domain) | resource |
| [cloudflare_pages_project.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/pages_project) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account that owns the projects and the zone of their domains. | `string` | n/a | yes |
| sites | Sites (may be empty) keyed by Pages project name (data-model.md Site.key, Site.hostname, Site.production\_branch). | <pre>map(object({<br/>    hostname          = string<br/>    production_branch = optional(string, "main")<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| projects | Map of project name to { name, subdomain, hostname }. subdomain is the real *.pages.dev name (it may carry a suffix); hostname comes from the attached domain, so a record built from it is created after the domain. |
<!-- END_TF_DOCS -->
