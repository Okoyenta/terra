# The alert mail sender (spec 012 US2; data-model.md Sending domain, Sender) on a mocked plan.

mock_provider "oci" {
  override_during = plan

  mock_resource "oci_email_email_domain" {
    defaults = { id = "ocid1.emaildomain.oc1.eu-frankfurt-1.mock" }
  }

  mock_resource "oci_email_dkim" {
    defaults = {
      dns_subdomain_name = "terra-202612._domainkey.alerts.example.com"
      # Oracle may end the target with a dot; Cloudflare stores it without.
      cname_record_value = "terra-202612.alerts.example.com.dkim.fra1.oracleemaildelivery.com."
    }
  }

  mock_resource "oci_email_sender" {
    defaults = { id = "ocid1.emailsender.oc1.eu-frankfurt-1.mock" }
  }
}

variables {
  compartment_id = "ocid1.compartment.oc1..mock-prod"
  zone_name      = "example.com"
  domain         = "alerts.example.com"
  sender         = "monitoring@alerts.example.com"
  dkim_selector  = "terra-202612"
  tags           = { env = "prod", stack = "global" }
}

run "exactly_the_three_sender_check_records" {
  command = plan

  assert {
    condition     = toset(keys(output.dns_records)) == toset(["alert-mail-spf", "alert-mail-dkim", "alert-mail-dmarc"])
    error_message = "Exactly three records, with fixed keys, and no MX: the subdomain receives no mail (FR-002, FR-003)."
  }

  assert {
    condition = (
      output.dns_records["alert-mail-spf"].type == "TXT" &&
      output.dns_records["alert-mail-spf"].name == "alerts.example.com" &&
      output.dns_records["alert-mail-spf"].content == "\"v=spf1 include:eu.rp.oracleemaildelivery.com ~all\""
    )
    error_message = "SPF is published on the sending subdomain, with Oracle's Europe include (research R3)."
  }

  assert {
    condition = (
      output.dns_records["alert-mail-dkim"].type == "CNAME" &&
      output.dns_records["alert-mail-dkim"].name == "terra-202612._domainkey.alerts.example.com" &&
      output.dns_records["alert-mail-dkim"].content == "terra-202612.alerts.example.com.dkim.fra1.oracleemaildelivery.com" &&
      output.dns_records["alert-mail-dkim"].proxied == false
    )
    error_message = "DKIM is an unproxied CNAME to the key's target, without a trailing dot (research R3)."
  }

  assert {
    condition = (
      output.dns_records["alert-mail-dmarc"].type == "TXT" &&
      output.dns_records["alert-mail-dmarc"].name == "_dmarc.alerts.example.com" &&
      output.dns_records["alert-mail-dmarc"].content == "\"v=DMARC1; p=reject\""
    )
    error_message = "DMARC on the subdomain tells receivers to reject mail that fails (FR-003)."
  }
}

run "one_domain_one_key_one_sender" {
  command = plan

  assert {
    condition = (
      oci_email_email_domain.this.name == "alerts.example.com" &&
      oci_email_dkim.this.name == "terra-202612" &&
      oci_email_sender.this.email_address == "monitoring@alerts.example.com" &&
      output.sender == "monitoring@alerts.example.com"
    )
    error_message = "The module creates the one sending domain, its key and the one sender (FR-001)."
  }

  assert {
    condition = alltrue([
      for t in [oci_email_email_domain.this.freeform_tags, oci_email_dkim.this.freeform_tags, oci_email_sender.this.freeform_tags] :
      t["env"] == "prod" && t["stack"] == "global" && t["role"] == "alert-mail" && t["managed_by"] == "terra"
    ])
    error_message = "Every resource carries the standard tags (constitution X)."
  }
}

run "rejects_the_zone_itself" {
  command = plan

  variables {
    domain = "example.com"
    sender = "monitoring@example.com"
  }

  expect_failures = [var.domain]
}

run "rejects_a_domain_outside_the_zone" {
  command = plan

  variables {
    domain = "alerts.example.org"
    sender = "monitoring@alerts.example.org"
  }

  expect_failures = [var.domain]
}

run "rejects_a_sender_on_another_domain" {
  command = plan

  variables {
    sender = "monitoring@example.com"
  }

  expect_failures = [var.sender]
}

run "rejects_a_bad_selector" {
  command = plan

  variables {
    dkim_selector = "Terra_2026"
  }

  expect_failures = [var.dkim_selector]
}
