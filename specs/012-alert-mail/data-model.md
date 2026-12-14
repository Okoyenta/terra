# Data Model: Alert Mail

## Sending domain (global, in `ai/prod`)

| Field | Value | Rule |
|---|---|---|
| name | `alerts.appliedintelligent.com` | a subdomain of the zone, never the zone itself (FR-002) |
| DKIM selector | `terra-202612` | lower-case letters, digits, dashes; at most 63 |
| records | SPF, DKIM, DMARC (research R3) | exactly three, all at or under the subdomain; none is an MX |

## Sender (global, in `ai/prod`)

| Field | Value | Rule |
|---|---|---|
| address | `monitoring@alerts.appliedintelligent.com` | on the sending domain; exactly one (FR-001). Equal in `global` and `bootstrap`; a script test compares them |

## Sending identity (bootstrap)

| Field | Value | Rule |
|---|---|---|
| name | `alert-mail` | user, group and policy |
| rights | one statement (research R4) | no other (FR-007) |
| credential types | SMTP only | every other identity keeps SMTP off |
| credentials | from `alert_mail_credentials` | see below |

## Credential labels (`alert_mail_credentials`)

| Rule | Value |
|---|---|
| count | 1 or 2 |
| label | lower-case letters, digits, dashes; no duplicates |
| delivered | the last in the list |

States of one credential: **created and delivered** → **still valid, no longer delivered** (a newer label
follows it) → **deleted**. After a leak it goes straight to deleted. A label is never reused.

## Secret `pons-alert-mail-smtp` (bootstrap, in `prod-vault`)

| Field | Content |
|---|---|
| `host` | `smtp.email.<region>.oci.oraclecloud.com` |
| `port` | `587` (number) |
| `username`, `password` | of the delivered credential |
| `from` | the sender address |

Readers: `pons`, and the administrators of the vault. Not `pons-uat-dev`, not any server. A new delivered
credential writes a new version; the name and id stay.

## Alarm (prod)

Six, with the queries and severities of research R7.

| Field | Value | Rule |
|---|---|---|
| volume limit | 80 in 24 hours | whole number from 1 to 96: 96 a day for 31 days is the last value under 3,000 |
| severity | WARNING for volume, CRITICAL for the other five | in the alarm and in its message |
| runbook | `alert-mail-volume` or `alert-mail-undelivered` | named in the message |
| destination | `prod-alerts` | never the mail service (FR-012) |
