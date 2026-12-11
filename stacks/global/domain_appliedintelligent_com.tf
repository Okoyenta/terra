# appliedintelligent.com: adopted exactly as live (spec 002 FR-006). Values come from the inventory in
# docs/proofs/0002-global-adoption/ (2026-12-07T11:26:52Z); nothing is tidied (FR-011). Record ids are
# used only by the import blocks in imports.tf. The apex A record (204.168.176.4, unused) was removed in
# spec 004: the apex is now prod's route to the app tunnel.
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
    records = {
      "a-admin" = {
        id      = "35f9abbfbdcb349f83f3226d51c97d2d"
        name    = "admin.appliedintelligent.com"
        type    = "A"
        content = "204.168.176.4"
        ttl     = 1
        proxied = true
      }
      "a-auth" = {
        id      = "c6f9ec59fa7db2175a5cd135ab47e015"
        name    = "auth.appliedintelligent.com"
        type    = "A"
        content = "98.83.187.235"
        ttl     = 1
        proxied = true
      }
      "a-customer" = {
        id      = "6277f96ff5cb2363f83d57c72e73b82f"
        name    = "customer.appliedintelligent.com"
        type    = "A"
        content = "89.167.49.216"
        ttl     = 1
        proxied = true
      }
      "a-dash" = {
        id      = "7a86607cc9dc9c59563bfa985bd42bf5"
        name    = "dash.appliedintelligent.com"
        type    = "A"
        content = "98.83.187.235"
        ttl     = 1
        proxied = true
      }
      "a-lab" = {
        id      = "d741f3ef4ce4cb86f8001001f2291dc5"
        name    = "lab.appliedintelligent.com"
        type    = "A"
        content = "204.168.176.4"
        ttl     = 1
        proxied = false
      }
      "a-www" = {
        id      = "00510fd631c8c23c76b75fe4eda266e5"
        name    = "www.appliedintelligent.com"
        type    = "A"
        content = "204.168.176.4"
        ttl     = 1
        proxied = false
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
      "ns-main-ns-1236" = {
        id      = "5c11ad581d1a0328c6fdfb91b916e409"
        name    = "main.appliedintelligent.com"
        type    = "NS"
        content = "ns-1236.awsdns-26.org"
        ttl     = 1
      }
      "ns-main-ns-1783" = {
        id      = "4ccd4d5ce526b73db920037e62494fa2"
        name    = "main.appliedintelligent.com"
        type    = "NS"
        content = "ns-1783.awsdns-30.co.uk"
        ttl     = 1
      }
      "ns-main-ns-259" = {
        id      = "c5602c4226768db2cc884e4bdd0bba8b"
        name    = "main.appliedintelligent.com"
        type    = "NS"
        content = "ns-259.awsdns-32.com"
        ttl     = 1
      }
      "ns-main-ns-843" = {
        id      = "883e49317ec9b36f29025e11983f3991"
        name    = "main.appliedintelligent.com"
        type    = "NS"
        content = "ns-843.awsdns-41.net"
        ttl     = 1
      }
      "ns-stage-ns-1438" = {
        id      = "b97ab8893c309c4163a5366098e31146"
        name    = "stage.appliedintelligent.com"
        type    = "NS"
        content = "ns-1438.awsdns-51.org"
        ttl     = 1
      }
      "ns-stage-ns-1804" = {
        id      = "75a86e19e4409b561cfb0fa1b697c951"
        name    = "stage.appliedintelligent.com"
        type    = "NS"
        content = "ns-1804.awsdns-33.co.uk"
        ttl     = 1
      }
      "ns-stage-ns-82" = {
        id      = "c51f071d72fc7848d27f66268fea7f52"
        name    = "stage.appliedintelligent.com"
        type    = "NS"
        content = "ns-82.awsdns-10.com"
        ttl     = 1
      }
      "ns-stage-ns-837" = {
        id      = "2bc5797f4fbd7cd55090e2b239912f26"
        name    = "stage.appliedintelligent.com"
        type    = "NS"
        content = "ns-837.awsdns-40.net"
        ttl     = 1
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
