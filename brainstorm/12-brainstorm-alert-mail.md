# Brief 12: Mail service for alerts

## Goal
Let the monitoring that pons runs email the owner when something breaks, without disturbing the
domain's existing mail or letting a leaked credential do more than send alerts.

## What
- A mail-sending service with one approved sender address for alerts.
- The DNS records that prove the mail is ours, so alerts do not land in spam.
- One credential that can only send, delivered to pons through the prod vault.
- **The domain's existing mail keeps working.** `appliedintelligent.com` already receives mail through
  Cloudflare and has an SPF record, and a name may have only one. Sending from a subdomain avoids
  touching it.
- A warning before the sending limit is reached, if the provider offers one.
- A runbook entry for rotating the credential and for alerts that stop arriving.

**In scope:** everything above, for alerts only.
**Out of scope:** Alertmanager and its rules (pons brief 3); mail to customers; login mail, which is not
needed while users sign in with Google only.
**Needed by:** pons brief 3.
**Open questions:**
- **Which service.** Oracle's own Email Delivery is the natural candidate: same account, same code.
  Confirm its current free limit, its price beyond that, and whether a new account may send to any
  address at once.
- Every bootstrap identity is barred from holding mail credentials today, by design. This needs a
  narrow exception for one identity.
- Alerts about a broken mail service cannot arrive by that mail service. The Better Stack heartbeat
  covers Alertmanager going silent, but not mail that is accepted and never delivered. A regular test
  alert may be needed.

## Why
pons's monitoring is planned to send alerts by email (decided 2026-12-14), and nothing in our accounts
can send any. terra's own alarms go through Oracle's notification service and Better Stack, which the
monitoring on our servers does not use. Without this, a full disk or a failed backup shows on a
dashboard nobody is looking at.

## Prompt for /specify
Give the monitoring on our production servers a way to send alert emails to the owner. Set up a
mail-sending service with one approved sender address, used for alerts only, and the domain records that
prove our mail is genuine so that alerts do not land in spam. The domain already receives mail through
another provider, and that must keep working unchanged. The sending credential can do nothing except
send mail from that address. It reaches our server-configuration repository only through the production
secret store and never appears in code, logs or outputs. The owner is warned before any sending limit is
reached, if the provider allows it. Done means: a test alert reaches the owner's inbox and passes the
sender checks; mail sent to the domain still arrives as before; the credential is refused for anything
other than sending; other environments cannot read it; and it can be rotated by following the written
steps. Customer email and login email are not part of this. The expected monthly cost must be stated and
should be zero.
