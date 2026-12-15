output "dns_records" {
  description = "The three sender-check records (SPF, DKIM, DMARC), in the shape modules/dns takes. There is no MX: the subdomain receives no mail."
  value = {
    "alert-mail-spf" = {
      name    = var.domain
      type    = "TXT"
      content = "\"v=spf1 include:${var.spf_include} ~all\""
      ttl     = 1
      proxied = false
    }
    "alert-mail-dkim" = {
      # Cloudflare lists names and targets in lower case without a trailing dot, and global's
      # unmanaged-record guard compares them as text: Oracle's form failed the first global plan
      # after the record was created (2026-12-15). Keeping Oracle's form would also show as drift.
      name    = lower(trimsuffix(oci_email_dkim.this.dns_subdomain_name, "."))
      type    = "CNAME"
      content = lower(trimsuffix(oci_email_dkim.this.cname_record_value, "."))
      ttl     = 1
      proxied = false
    }
    # One sender and no history, so mail that fails is rejected from the start (research R3).
    "alert-mail-dmarc" = {
      name    = "_dmarc.${var.domain}"
      type    = "TXT"
      content = "\"v=DMARC1; p=reject\""
      ttl     = 1
      proxied = false
    }
  }
}

output "sender" {
  description = "The approved sender address."
  value       = oci_email_sender.this.email_address
}

output "email_domain_id" {
  description = "OCID of the sending domain."
  value       = oci_email_email_domain.this.id
}
