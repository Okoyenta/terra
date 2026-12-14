# Research: Alert Mail

Read 2026-12-14. "Verify" marks what only a real run can settle; each has a fallback and is listed at
the end.

## R1. Provider: OCI Email Delivery

- **Decision**: OCI Email Delivery in `eu-frankfurt-1`, over plain authenticated SMTP.
- **Rationale**: same account, provider and alarm route; no new supplier or token. The Always Free page
  gives 3,000 emails a month. The account is Pay As You Go, whose limit is 50,000 emails a day and 18,000
  a minute. Nothing in the pages read restricts recipients. SMTP is a standard, so moving elsewhere
  later changes the secret and three records only (constitution IX).
- **Cost**: 0 USD. An Oracle blog gives 0.085 USD per 1,000 emails beyond the free ones; the price list
  itself could not be opened. On that figure the worst case, 50,000 emails a day from a leaked
  credential, is about 4 USD a day; R7 warns at 80 emails and the budget alerts at 1 USD.
- **Alternatives**: a third-party mail service (new supplier, account and write token); Cloudflare
  (routes the domain's incoming mail today; changing that is what the spec forbids); Better Stack or
  OCI Notifications directly from Alertmanager (not email from our monitoring, and the owner chose email).

## R2. Where each part lives

- **Decision**: `global` creates the sending domain, its DKIM key, the sender and the three records, in
  compartment `ai/prod`. `prod` creates the alarms. `bootstrap` creates the identity, credential and secret.
- **Rationale**: the records need values the mail service generates, and `global` may not read `prod`.
  `global` already owns every record that is not a tunnel's, and already creates the permanent uat pieces
  in `ai/uat`, so this has a precedent. The alarms need the `prod-alerts` topic, which is prod's, and need
  nothing from `global`: they query metrics by compartment.
- **Alternatives**: everything in `prod` (the unmanaged-record guard would have to accept TXT records it
  does not know, which weakens it); alarms in `global` (it would look up a resource of prod's).

## R3. Names and records

- **Decision**: domain `alerts.appliedintelligent.com`, sender `monitoring@alerts.appliedintelligent.com`,
  DKIM selector `terra-202612`. Records, all new names:

| Type | Name | Content |
|---|---|---|
| TXT | `alerts.appliedintelligent.com` | `v=spf1 include:eu.rp.oracleemaildelivery.com ~all` |
| CNAME | from the DKIM key: `terra-202612._domainkey.alerts.appliedintelligent.com` | from the DKIM key |
| TXT | `_dmarc.alerts.appliedintelligent.com` | `v=DMARC1; p=reject` |

- **Rationale**: the main domain has an SPF record (checked live), and a name may have only one. The
  Europe include resolves today. DMARC passes when SPF or DKIM passes *and* matches the visible sender;
  DKIM signs with our subdomain, so DKIM carries it. Oracle suggests starting DMARC at `none`; that advice
  is for domains with unknown senders, and this one is new with a single sender, so `reject` is safe from
  the start. No report address: the subdomain receives no mail.
- **Not added**: a custom return path. SPF still passes on Oracle's own envelope domain, and it would add
  an MX record for no gain. No DMARC record on the main domain: that would affect existing mail.
- **How**: the module outputs a `dns_records` map with fixed keys; `global` merges it into the zone's
  records at the `module.dns` call. `imports.tf` reads `local.domains`, so it is unaffected. A trailing
  dot on the CNAME value is trimmed, or Cloudflare would show a permanent difference.

## R4. The sending identity

- **Decision**: one more entry, `alert-mail`, in bootstrap's identity map. `modules/ci-identity` gains
  `smtp_credentials` (a list of 0 to 2 labels) and `smtp_secret`. The SMTP capability is on only when the list
  is not empty. Its single statement:

  `Allow group GROUP to use approved-senders in compartment ai:prod where target.approved-sender.emailaddress = 'monitoring@alerts.appliedintelligent.com'`

- **Rationale**: sending needs `APPROVED_SENDER_USE`, which `use approved-senders` gives; the condition
  variable is in Oracle's policy reference. The user has no API key, password or token, so the policy's
  read part cannot be used through the API.
- **Fallback** if OCI refuses the condition: drop it. `global` creates the only sender in `ai/prod`, so
  the reach is the same until a second one is added, and a test forbids that.
- **Alternatives**: a separate module (repeats user, group, capabilities and policy).

## R5. Rights the pipeline needs first

- **Found**: SMTP credentials are their own policy type. `manage users` does not cover them.
- **Decision**: a first bootstrap apply adds only rights, because a right granted in an apply may not work
  yet later in the same apply:

| Identity | Added |
|---|---|
| `terraform-identity` | `manage credentials in tenancy` |
| `terraform-identity-plan` | `read credentials in tenancy` |
| `terraform-ci` | `manage email-family in compartment ai:prod` |
| `terraform-ci-plan` | `read email-family in compartment ai:prod` |

- `terraform-identity` is already admin-equivalent, so this widens nothing in practice. The everyday rights are
  on `ai:prod` only, not in `everyday_families`, which would include dev.

## R6. Keeping the password out of plans and logs

- **Found**: the provider does not mark `oci_identity_smtp_credential.password` as sensitive (checked in
  its schema). Creating one is safe ("known after apply"), but a plan that **removes** one prints it. Pull
  request comments are already redacted by `plan-comment.sh`; the raw `terraform plan` step log in
  `plan.yml` and `apply.yml` is not.
- **Decision**: pipe that step through `scripts/plan-comment.sh --redact-only`, with `pipefail`, in both
  workflows and for every root, before any password exists. The secret's content is wrapped in
  `sensitive()`. A script test checks that both workflows keep the filter and that no output carries a
  password.
- **Filter defect found** (tested 2026-12-14): its pattern ends at the first quote, even an escaped one, so
  `"ab\"cdEF9Z"` leaves `cdEF9Z` visible. It also leaves the new value of a `"old" -> "new"` change. PR 1
  fixes both: match `"([^"\\]|\\.)*"`, and the part after `->` when there is one.
- `key` of the existing S3 keys has the same gap and gets the same protection.
- The password is in bootstrap's state, which only the identity credentials and the owner read.

## R7. Alarms

- **Decision**: module `mail-alarms`, called by `prod`, namespace `oci_emaildelivery`, topic `prod-alerts`:

| Alarm | Query | Severity | Runbook |
|---|---|---|---|
| `prod-alert-mail-volume` | `EmailsAccepted[1d].grouping().sum() >= 80` | WARNING | `alert-mail-volume` |
| `prod-alert-mail-hard-bounced` | `EmailsHardBounced[1h].grouping().sum() > 0` | CRITICAL | `alert-mail-undelivered` |
| `prod-alert-mail-soft-bounced` | `EmailsSoftBounced[1h].grouping().sum() > 0` | CRITICAL | same |
| `prod-alert-mail-suppressed` | `EmailsSuppressed[1h].grouping().sum() > 0` | CRITICAL | same |
| `prod-alert-mail-blocked` | `EmailsBlocklist[1h].grouping().sum() > 0` | CRITICAL | same |
| `prod-alert-mail-complaint` | `EmailComplaints[1h].grouping().sum() > 0` | CRITICAL | same |

- **Rationale**: Oracle documents all six metrics. One alarm each, because a joined query may say nothing
  when one metric has never been sent. A complaint (marking an alert as spam) puts the owner's address on
  the suppression list, after which every alert is dropped. 80 a day is 2,480 in a 31-day month.
- **Uncertain**: Oracle's pages disagree on a `1d` interval for alarms. Fallback `24h`, then
  `[1h] >= 5` with the same runbook entry: 4 an hour for 31 days is 2,976, still under 3,000. A higher
  hourly limit could let the free emails run out unseen.

## R8. Rotation without a code change, and without losing an alert

- **Problem**: the existing `replace` route deletes the old key in the same apply, so alerts would fail
  until pons has read the new one.
- **Decision**: the list of credential labels comes from a GitHub repository variable,
  `ALERT_MAIL_CREDENTIALS`, default `["1"]`, passed to bootstrap as `TF_VAR_alert_mail_credentials`. The
  **last** label is the one written to the vault.

| Step | Value | Effect |
|---|---|---|
| Normal | `["1"]` | one credential |
| Rotation starts | `["1","2"]` | 2 is created and delivered; 1 still works |
| pons re-reads; a test alert arrives | | |
| Rotation ends | `["2"]` | 1 is deleted; the secret does not change |
| Leak | `["2"]` directly | 1 is deleted and 2 created in one apply; mail stops until pons re-reads |

- **Rationale**: OCI allows two SMTP credentials per user, exactly what an overlap needs. Labels are not
  secret. The counts check in `apply.yml` still applies.
- **Alternatives**: `replace` (gap); two permanent credentials with the newer one used (the old one would
  never be refused); a variable in code (a code change).
- Yearly: `key_inventory` lists it with its rotate-by date. It is not replaced automatically, because that
  would skip the overlap.

## R9. The secret

- **Decision**: `pons-alert-mail-smtp` in `prod-vault`, JSON `host`, `port`, `username`, `password`,
  `from`. Host `smtp.email.eu-frankfurt-1.oci.oraclecloud.com` (built from the region; it resolves), port
  587 with STARTTLS, AUTH PLAIN. Added to `pons_secret_names` and to `pons_prod_secrets` in
  `scope-proof.sh`.
- **Rationale**: follows `pons-media-*`. Alertmanager supports 587 with STARTTLS in every version; support
  for 465 depends on the version. Oracle's SMTP page documents 465 and other guides 587.
- **Network**: servers may already connect out to anything, so nothing changes and no uat run is needed.

## R10. Order

1. **Bootstrap rights and log filter** (R5, R6).
2. **Global**: domain, DKIM key, sender, records. Wait until DKIM is active.
3. **Prod**: alarms, so they exist before anything can send.
4. **Bootstrap credential**: identity, credential, secret, pons's right. Then the proofs.

- **Rollback**: revert in reverse order. No step changes or removes an existing record, and nothing holds
  data. Removing the prod alarms needs `allow-destroy`.

## R11. Proof

- **Decision**: `scripts/alert-mail-proof.sh`, run by the owner. It reads the secret with the pons profile
  into memory, and passes it on standard input over SSH to a short Python program on a production server
  (Python and its mail library are part of Ubuntu). Nothing is written to disk or shown as an argument.
  Cases: the approved sender is accepted three times; another address on the subdomain and one on the main
  domain are refused; a wrong password is refused, which shows that a refusal is real. With
  `SECRET_STAGE=PREVIOUS` it expects the old credential to be refused after a rotation.
- "Nothing but sending" is shown from the identity: the API lists no API key, token or S3 key, and the
  capability flags are off except SMTP. A mail password has no API or console route to try.

## Verify on the first real run

| # | What | Fallback |
|---|---|---|
| V1 | Creating the DKIM key finishes before its CNAME exists (otherwise the apply waits for a record it has not made) | Re-run the apply; if it still waits, bring the created key's CNAME in with a follow-up PR |
| V2 | The sender can be created before DKIM is active | Re-run the apply once DKIM is active |
| V3 | OCI accepts the condition on the sender's address (R4) | Drop the condition |
| V4 | `read credentials` is enough for the plan credential to refresh | Use the verb the error names |
| V5 | The `1d` alarm interval (R7) | `24h`, then 5 an hour |
| V6 | The six metrics appear in `ai/prod` and their sum matches the mail sent; suppression might be reported at tenancy level | Point that alarm at the compartment that shows it, adding the read right if needed |
| V7 | The free allowance and price on the first invoice with mail on it | Record it; raise with the owner if not 0 |

## Sources

- <https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm>
- <https://docs.oracle.com/en-us/iaas/Content/General/service-limits/default.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Email/Reference/metricsalarms_topic-Available_Metrics_oci_emaildelivery.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Identity/Reference/emailpolicyreference.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Identity/Reference/iampolicyreference.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Email/Tasks/configurespf.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Email/Reference/gettingstarted_topic-create-email-domain.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Email/Tasks/configuresmtpconnection.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Email/Concepts/overview.htm>
- <https://docs.oracle.com/en-us/iaas/Content/Monitoring/Reference/mql.htm>
- <https://blogs.oracle.com/cloud-infrastructure/post/announcing-support-for-large-email-messages-in-email-delivery-service> (price)
