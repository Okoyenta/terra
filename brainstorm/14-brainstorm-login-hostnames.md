# Brief 14: Login hostnames

## Goal
Give the shared login service a public address for users and a separate, protected address for its
administrator, so the admin pages are never offered to the internet.

## What
- `auth.appliedintelligent.com` points to the `app` server's tunnel and is public, because every user
  signs in there.
- A second hostname for the login service's admin pages, behind Cloudflare Access and limited to the
  owner.
- **The `auth` name must be free first.** An old, unused A record held it; the DNS clean-up that ships
  with this brief removes it.
- An outside uptime monitor on the public address, started only when pons serves it.
- **Monitors that switch on separately.** Today one switch (`sites_monitored`) covers every public
  hostname and checks only the front page. Adding `auth` as things stand would raise false alarms, or
  keep the two site monitors off until login is ready.

**In scope:** everything above; letting prod own the `auth` name, as was done for the apex.
**Out of scope:** Keycloak itself, and refusing admin pages on the public address (pons brief 6); the
Google sign-in clients (the owner).
**Needed by:** pons brief 6.
**Open questions:**
- ~~Whether anything still uses the old `auth` record~~ Resolved 2026-12-14: the owner confirms that
  `auth`, `dash`, `admin`, `lab`, `www`, `main` and `stage` are unused. The clean-up removes all of them.
  `customer` still answers and stays.
- The admin hostname. `auth-admin` is free; so is `admin`, but it says less.
- Which page the monitor checks. It must fail when login is broken, not only when the server is down.

## Why
Every product depends on this one address, so an outage here is an outage everywhere. Its admin pages
can create users and change who may sign in, so they need the same protection as Grafana. Access works
per hostname, so protecting the admin pages that way takes a second name.

## Prompt for /specify
Provide the two addresses our shared login service needs. The public one, at our "auth" name,
reaches the app server through its tunnel so that users of every product can sign in. The second is
for the login service's administration pages; it reaches the same server, but only the owner can
open it, after passing our access login. The "auth" name is already free, because the old record
that used it has been removed. The public address gets an outside uptime monitor that fails when
sign-in is not working, not just when the server is off. Monitors can be switched on one address at
a time, so an address that is not serving yet raises no alarm and does not hold back the others.
Done means: the public address reaches the app server; the administration address asks for our
access login and refuses anyone else; no other name in the domain changes; and the monitor stays
silent until it is switched on, then alerts on a failure. The login service itself is not part of
this. The cost is zero.
