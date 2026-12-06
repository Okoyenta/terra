# Brief 2: Global stack, budget and drift check

## Goal
Bring the cost guard and our live domains under code without
breaking anything that is running, and catch any change made by hand within a week.

## What
- (The prod, uat and dev compartments are created by bootstrap, brief 1, since its identity rules
  name them.)
- The tenancy budget: 20 USD a month, with alerts at 1 USD, 50%, 100% and forecast, emailed to the
  owner.
- Adopting the existing Cloudflare zones and **all their live DNS records exactly as they are**.
  The proof is a plan with zero changes, and any difference is fixed in code, never in Cloudflare.
- Domain registration settings: auto-renew, transfer lock, WHOIS privacy.
- In a separate, later pull request: always-HTTPS and minimum TLS 1.2 on every zone, with sites
  and email checked afterwards.
- A weekly drift check on the global stack. When it finds a change, it opens or updates a single
  `drift` issue containing the plan and fails the run.

**In scope:** everything above.
**Out of scope:** R2 and Pages (brief 8); prod DNS records that point at tunnels (brief 4).
**Open questions:**
- Which domains are in scope, and which address receives budget alerts.
- Whether any DNS record must stay outside terra, for example one owned by an email provider. If
  so, it needs a recorded exception.

## Why
Our domains are live, so a careless takeover could break email or the sites. Adopting first with
zero changes, then changing settings separately, makes any breakage traceable to one change. The
budget is the real guard against surprise bills and must exist before any server. Drift detection
is what keeps "nothing by hand" true over time.

## Prompt for /specify
Bring our account-wide resources under code: a tenancy budget
of 20 USD a month that emails the owner at 1 USD of any spend, at 50%, at 100% and on forecast; and
our existing Cloudflare domains. The domains are live and some carry real DNS records such as email
and site records, so adopting them must change nothing. Every existing zone and record is brought
under code exactly as it is, and the proof is a plan that shows zero changes. The domain
registration settings (auto-renew, transfer lock, privacy) are also managed. Only after adoption,
in a separate small change, are always-HTTPS and a minimum of TLS 1.2 switched on, with sites and
email checked afterwards, so that any breakage points to one change. A weekly drift check plans the
global stack. When anything has changed outside code, it opens or updates a single drift issue
containing the plan and fails the run, because drift is treated as an incident. The cost is zero.
