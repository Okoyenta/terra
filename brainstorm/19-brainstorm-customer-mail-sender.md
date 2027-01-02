# Brief 19: A sender for customer mail

**Draft, 2 Jan 2027.** Needed by fabrica brief 1 (notifications) and pons brief 18 (newsletters).

## Goal
Let our products email customers from our domain, without putting the domain's own mail or our alerts at risk.

## What
- Oracle Email Delivery, already used for alerts (spec 012), gains senders for customers.
- **Separate from alerts.** Alerts keep `alerts.appliedintelligent.com`. Customer mail gets its own
  subdomain, so that a complaint about one never blocks the other.
- **Product mail apart from newsletters**, so that a newsletter people dislike cannot stop receipts.
- The records that prove the mail is ours, for each new subdomain.
- Credentials that can only send, each from its own address only. Production and staging have different ones,
  and staging can never send as production.
- Alarms for bounces, complaints and volume, each with a runbook entry, and written rotation steps.

**In scope:** everything above, up to the secrets in the vaults.
**Out of scope:** the messages and templates (fabrica); the newsletter tool (pons brief 18); the mailbox that
receives support mail, which the owner rents; any change to the domain's existing mail records.
**Open questions:**
- **Cost to confirm.** Spec 012's research found 3,000 free emails a month, which alerts share, and about 0.085 USD
  per 1,000 after that, from an Oracle blog and not yet seen on an invoice. Ten thousand a month would then cost
  about 0.60 USD.
- Spec 012 allows one identity to hold a mail credential and warns at 80 emails in 24 hours. Both are written for
  alerts, so what changes for customers?
- How bounces reach the tools that must act on them.
- Where replies go. People do reply to receipts, so probably to the support address.
- How staging mail is kept from real people: an allowed list of test addresses.

## Why
Nothing we have may email a customer: the contract in `docs/pons/alert-mail.md` forbids it. Trust in a sending
address is slow to earn and quick to lose, so keeping kinds of mail apart from the first day is cheap, and
separating them later is not.

## Prompt for /specify
Give our products a way to email customers from our own domain. Product mail, such as receipts and account
notices, and newsletters each have their own sending address, apart from each other and from the one our alerts
use, so trouble with one never stops another. The domain's existing mail keeps working unchanged. Each sending
credential can only send, and only from its own address; staging and production have different ones, and neither
can send as the other. Credentials reach the servers only through the secret stores and never appear in code,
logs or outputs. The owner is warned about bounces, complaints and unusual volume before a limit is reached.
Done means: a test message of each kind reaches inboxes at two large mail providers and passes the sender checks;
a credential is refused for any other address and any other action; alert mail and the domain's incoming mail
work as before; each alarm has been seen to fire; and a credential has been rotated by following the written
steps. The messages themselves, the newsletter tool and the support mailbox are not part of this. The monthly
cost must be stated, at today's volume and at ten thousand messages a month.
