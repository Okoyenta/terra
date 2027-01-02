# Brief 20: Addresses for the company's own tools

**Draft, 2 Jan 2027.** Needed by pons briefs 15 and 17 to 19, and fabrica brief 2. Add each address when its
tool is being built, not all at once.

## Goal
Let the owner open each company tool from any browser while nobody else can, with only the few pages customers
need left public.

## What

| Tool | Runs on | Who may open it |
|---|---|---|
| Error tracker (pons 17) | `workers` | The owner. Receiving errors may need one public path |
| Newsletter tool (pons 18) | `workers` | The owner. Confirm, preferences and unsubscribe pages are public |
| Support desk (pons 19) | `workers` | The owner |
| Billing screens (pons 15, Kill Bill's Kaui) | `app` | The owner |
| Admin dashboard (fabrica 2) | Cloudflare Pages | The owner |

- Each tool has its own exact name with Cloudflare Access in front, as `grafana` and `auth-admin` have today.
- **The name must be created before its tool is running.** Since spec 017, an unused name reaches the public web
  proxy on `app`, with no login in front.
- A public path is opened one by one, by exact path, and everything else on that name stays closed.

**In scope:** names, routes, Access rules, and outside monitors for what customers depend on.
**Out of scope:** the tools (pons, fabrica); staff accounts inside them; a second staff member, although the
rules should make adding one a single change.
**Open questions:**
- The names. Names are easy to guess, so nothing may rely on them being secret.
- Whether Access can leave single paths open on the free plan in the way each tool needs.
- The Pages project also has a `pages.dev` address that would skip Access. It must be closed too.
- Better Stack's free plan has 10 monitors, mostly reserved for products. Only the public pages would need one.
- Payment notices for Kill Bill may need a public path as well. That belongs here once the provider is known.

## Why
These tools hold customers' names, messages and payments. They are also ordinary web applications that get
security fixes, and one person cannot always patch the same day. A closed door in front means that a flaw in a
tool is not open to the whole internet.

## Prompt for /specify
Give each of the company's internal tools its own address that only the owner can open: error tracking,
newsletters, support, billing screens and an admin dashboard. Each is added when its tool is built, as one
change. The sign-in check happens before a request reaches the tool. Where customers need a page, such as
unsubscribe, only that exact path is open and everything else on the address stays closed. An address exists and
is closed before its tool starts. Done means, for each tool added: the owner opens it after signing in; a visitor
without a login is refused on every path except the listed public ones; no other address reaches the same tool
without the check; every existing address answers as before; and adding a second staff member takes one change.
The tools themselves and the accounts inside them are not part of this. The monthly cost is zero.
