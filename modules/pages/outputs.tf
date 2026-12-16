# Contract: specs/008-r2-backups-pages/contracts/r2-and-pages-modules.md.

output "projects" {
  description = "Map of project name to { name, subdomain, hostname }. subdomain is the real *.pages.dev name (it may carry a suffix); hostname comes from the attached domain, so a record built from it is created after the domain."
  value = {
    for k, p in cloudflare_pages_project.this : k => {
      name      = p.name
      subdomain = p.subdomain
      hostname  = cloudflare_pages_domain.this[k].name
    }
  }
}
