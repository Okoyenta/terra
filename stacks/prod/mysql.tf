# The company's main database (spec 006): the free MySQL system in the data subnet at 10.10.2.20,
# reachable only from db-client members (app and workers) through the mysql NSG (spec 003 rule).
# Deletion-protected and never rebuilt by Oracle's upgrades; the admin password lives only in the
# prod vault as pons-mysql-admin. Databases and users inside MySQL are pons's (constitution VIII).

module "mysql" {
  source = "../../modules/mysql"

  env                 = "prod"
  compartment_id      = local.compartment_id
  availability_domain = local.availability_domains[0]

  subnet_id   = module.network.subnet_ids["data"]
  subnet_cidr = "10.10.2.0/24"
  nsg_ids     = [module.network.nsg_ids["mysql"]]

  maintenance_window_start = var.mysql_maintenance_window_start

  vault          = local.vault
  alarm_topic_id = module.alerts.topic_id
  contact_email  = var.alert_email

  tags = local.tags
}
