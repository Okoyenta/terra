# Alarms on the mail service production monitoring sends alerts through (spec 012 US5). The sender is
# created by global in this compartment (stacks/global/alert-mail.tf); nothing here reads it, because
# the alarms query the service's metrics by compartment (research R2).
module "mail_alarms" {
  source = "../../modules/mail-alarms"

  env            = "prod"
  compartment_id = local.compartment_id
  alarm_topic_id = module.alerts.topic_id
  tags           = local.tags
}
