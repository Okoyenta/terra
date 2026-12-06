# Brief 10: dev

## Goal
Give the owner a coding server for T3 Code and agents, reachable only through Cloudflare Access,
cut off from all prod data, running only when wanted and never forgotten overnight.

## What
- A dev environment (10.30.0.0/16) with one A1 server (1 core, 6 GB, 47 GB), built from the same
  network and server modules. Applies go through CI with approval.
- A tunnel with its token in a dev vault, and `ssh-dev` and `code.appliedintelligent.com` behind
  Access.
- **No path** to MySQL, the AI PostgreSQL or prod servers, proven by checks after apply.
- **Start** and **stop** buttons in CI, using a dev operator key that can only start and stop
  instances in dev, plus a **nightly automatic stop** at a chosen time. Running or stopped state is
  never treated as drift.
- Server alarms to the low-priority topic. "Down" must not fire when dev was stopped on purpose.

**In scope:** everything above.
**Out of scope:** T3 Code, Node and agent tools on the server (pons's `dev` role).
**Open questions:**
- The nightly stop time.
- Whether to add a separate dev budget later if the 1 USD alert becomes noise.

## Why
Coding agents need a server, but they must never be able to reach production data. Prod already
uses the strict free allowance, so dev costs about $0.02 for each hour it runs until a larger
allowance is confirmed. Start/stop buttons and a nightly stop keep that cost small and stop a
forgotten session from running up a bill.

## Prompt for /specify
Provide a development server for the owner's coding tools and agents, in its own network with no
path to the production database, the AI database or any prod server, and reachable only through
Cloudflare Access for SSH and the coding web interface. It is built from the same building blocks
as prod and changed only through CI with approval. Because it costs money while running until a
larger free allowance is confirmed, it stays stopped by default. The owner starts and stops it with
buttons, using a credential that can only start and stop it, and it is stopped automatically every
night at a chosen time. Its running state is never reported as drift, and its alarms go to a
low-priority channel without reporting a deliberate stop as an outage. Checks after apply prove it
cannot reach any prod resource. It costs about $0.02 per running hour until a larger free allowance
is confirmed. The 1 USD budget alert is expected to fire in months when dev is used.
