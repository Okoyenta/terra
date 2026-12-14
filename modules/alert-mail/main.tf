# Alert mail on OCI Email Delivery: one sending subdomain, its DKIM key and one approved sender
# (spec 012). The module returns the DNS records instead of creating them, so that the zone's owner
# keeps every record in one place (research R2). The credential that may use the sender is
# bootstrap's, and the alarms are prod's (modules/mail-alarms).

locals {
  tags = merge(var.tags, { role = "alert-mail", managed_by = "terra" })
}

resource "oci_email_email_domain" "this" {
  compartment_id = var.compartment_id
  name           = var.domain
  description    = "Sends alert mail only; receives none."

  freeform_tags = local.tags
}

# Signs alert mail as the sending domain, which is what makes DMARC pass (research R3).
resource "oci_email_dkim" "this" {
  email_domain_id = oci_email_email_domain.this.id
  name            = var.dkim_selector
  description     = "Signing key of ${var.domain}."

  freeform_tags = local.tags
}

resource "oci_email_sender" "this" {
  compartment_id = var.compartment_id
  email_address  = var.sender

  freeform_tags = local.tags

  # The sender belongs to the domain, but takes no reference to it.
  depends_on = [oci_email_email_domain.this]
}
