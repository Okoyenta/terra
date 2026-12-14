# The address production monitoring sends alerts from (spec 012). It is created here, in ai/prod, and
# not in the prod stack, because its records need values the mail service generates, and global owns
# every record that is not a tunnel's (research R2). uat.tf does the same for ai/uat. The domain's own
# mail (Cloudflare Email Routing) is untouched: everything is at or under alerts.<zone>.
#
# The sender address must equal alert_mail_sender in bootstrap, which lets one credential use it.

locals {
  alert_mail_zone   = "appliedintelligent.com"
  alert_mail_domain = "alerts.appliedintelligent.com"
  alert_mail_sender = "monitoring@alerts.appliedintelligent.com"

  # Records another module generates, merged into their zone in domains.tf. They are not adopted, so
  # they have no id and stay out of local.domains, which imports.tf reads.
  generated_records = {
    (local.alert_mail_zone) = module.alert_mail.dns_records
  }
}

data "oci_identity_compartments" "prod" {
  compartment_id = data.oci_identity_compartments.ai.compartments[0].id
  name           = "prod"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(coalesce(self.compartments, [])) == 1
      error_message = "Expected exactly one active ai/prod compartment (bootstrap)."
    }
  }
}

module "alert_mail" {
  source = "../../modules/alert-mail"

  compartment_id = data.oci_identity_compartments.prod.compartments[0].id
  zone_name      = local.alert_mail_zone
  domain         = local.alert_mail_domain
  sender         = local.alert_mail_sender
  dkim_selector  = "terra-202612"
  tags           = { env = "prod", stack = "global" }
}
