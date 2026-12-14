# appliedintelligent.com: adopted exactly as live (spec 002 FR-006). Values come from the inventory in
# docs/proofs/0002-global-adoption/ (2026-12-07T11:26:52Z); nothing is tidied (FR-011). Record ids are
# used only by the import blocks in imports.tf. The apex A record (204.168.176.4, unused) was removed in
# spec 004: the apex is now prod's route to the app tunnel. On 2026-12-14 the owner confirmed that admin,
# auth, dash, lab, www (old servers) and the main and stage delegations (old AWS zones) are unused, and
# they were removed too. `customer` still answers and stays.
locals {
  domain_appliedintelligent_com = {
    zone_id   = "03ae8100378edd2e7c4174de49984350"
    zone_type = "full"
    # Switched on in the secure-transport change (spec 002 US3); adopted as off / 1.0.
    settings = {
      always_use_https = "on"
      min_tls_version  = "1.2"
    }
    # Registered at Spaceship, not Cloudflare Registrar: not verified here (plan.md exception E3).
    registration = null
    # Tunnel hostnames owned by the prod stack (spec 004 R6, FR-014). global's guard accepts only a
    # CNAME to <uuid>.cfargotunnel.com at these names; any other record there still fails.
    records_owned_elsewhere = {
      "appliedintelligent.com"             = "prod"
      "staging.appliedintelligent.com"     = "prod"
      "ssh-app.appliedintelligent.com"     = "prod"
      "ssh-workers.appliedintelligent.com" = "prod"
      "grafana.appliedintelligent.com"     = "prod"
      # Routed to the uat tunnel, which global's own uat.tf creates outside module.dns (spec 005 R12).
      "ssh-uat.appliedintelligent.com" = "uat"
      # Routed to the dev server's tunnel, created by the dev stack (spec 010 research R5, R6).
      "ssh-dev.appliedintelligent.com" = "dev"
      "code.appliedintelligent.com"    = "dev"
      "vscode.appliedintelligent.com"  = "dev"
    }
    # TEMPORARY: the unused records removed from `records` below are still live until this change is
    # applied, and the guard reads live records before the destroy (same as the apex, #26). Remove this
    # list in a follow-up PR once they are gone; a stale entry matches nothing.
    unmanaged_record_exceptions = [
      "A admin.appliedintelligent.com 204.168.176.4",
      "A auth.appliedintelligent.com 98.83.187.235",
      "A dash.appliedintelligent.com 98.83.187.235",
      "A lab.appliedintelligent.com 204.168.176.4",
      "A www.appliedintelligent.com 204.168.176.4",
      "NS main.appliedintelligent.com ns-1236.awsdns-26.org",
      "NS main.appliedintelligent.com ns-1783.awsdns-30.co.uk",
      "NS main.appliedintelligent.com ns-259.awsdns-32.com",
      "NS main.appliedintelligent.com ns-843.awsdns-41.net",
      "NS stage.appliedintelligent.com ns-1438.awsdns-51.org",
      "NS stage.appliedintelligent.com ns-1804.awsdns-33.co.uk",
      "NS stage.appliedintelligent.com ns-82.awsdns-10.com",
      "NS stage.appliedintelligent.com ns-837.awsdns-40.net",
    ]
    records = {
      "a-customer" = {
        id      = "6277f96ff5cb2363f83d57c72e73b82f"
        name    = "customer.appliedintelligent.com"
        type    = "A"
        content = "89.167.49.216"
        ttl     = 1
        proxied = true
      }
      "mx-route1" = {
        id       = "a0027db26a3577f8329fbdccc7b40012"
        name     = "appliedintelligent.com"
        type     = "MX"
        content  = "route1.mx.cloudflare.net"
        ttl      = 1
        priority = 6
      }
      "mx-route2" = {
        id       = "f07483b28a48ae0476ac77fdcaa53893"
        name     = "appliedintelligent.com"
        type     = "MX"
        content  = "route2.mx.cloudflare.net"
        ttl      = 1
        priority = 61
      }
      "mx-route3" = {
        id       = "52013c41c3e498bb16cf20b7f37896bd"
        name     = "appliedintelligent.com"
        type     = "MX"
        content  = "route3.mx.cloudflare.net"
        ttl      = 1
        priority = 69
      }
      "txt-google-verification" = {
        id      = "c427b68b2b240445e6e98481d02aa1b3"
        name    = "appliedintelligent.com"
        type    = "TXT"
        content = "\"google-site-verification=I6FIffOeLTLzIPW80-V8I523szoe5ZuiuIssalvUxm0\""
        ttl     = 3600
      }
      "txt-spf" = {
        id      = "2e42fa6c9ac7b51f69747c855dab6183"
        name    = "appliedintelligent.com"
        type    = "TXT"
        content = "\"v=spf1 include:_spf.mx.cloudflare.net ~all\""
        ttl     = 1
      }
      "txt-cf2024-1-domainkey-dkim" = {
        id      = "02f4fd0f557736589db13b90fe50603f"
        name    = "cf2024-1._domainkey.appliedintelligent.com"
        type    = "TXT"
        content = "\"v=DKIM1; h=sha256; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAiweykoi+o48IOGuP7GR3X0MOExCUDY/BCRHoWBnh3rChl7WhdyCxW3jgq1daEjPPqoi7sJvdg5hEQVsgVRQP4DcnQDVjGMbASQtrY4WmB1VebF+RPJB2ECPsEDTpeiI5ZyUAwJaVX7r6bznU67g7LvFq35yIo4sdlmtZGV+i0H4cpYH9+3JJ78k\" \"m4KXwaf9xUJCWF6nxeD+qG6Fyruw1Qlbds2r85U9dkNDVAS3gioCvELryh1TxKGiVTkg4wqHTyHfWsp7KD3WQHYJn0RyfJJu6YEmL77zonn7p2SRMvTMP3ZEXibnC9gz3nnhR6wcYL8Q7zXypKTMD58bTixDSJwIDAQAB\""
        ttl     = 1
      }
    }
  }
}
