# Brief 5: uat

## Goal
Let the owner test any branch on a real, throwaway server built exactly like prod that can never
touch prod, and is always cleaned up within 3 hours.

## What
- A uat environment (10.20.0.0/16) with one server, built from **the same** network and server
  modules as prod.
- Its own tunnel, with the token in a uat vault read by the server's identity, and `ssh-uat` behind
  Access.
- The same server alarms as prod, routed to a **separate low-priority topic**.
- A create/destroy button in CI that runs from a chosen branch with no extra approval click. It
  uses a **uat-only key** that can touch only the uat compartment.
- uat state in **its own store**, which the prod key cannot see and the uat key cannot use to see
  prod.
- An hourly reaper that destroys uat once it is more than 3 hours old.
- Only one uat can exist at a time.
- The run summary lists what pons needs: server name, SSH hostname, tags.
- When this lands, the "no uat yet" exception from briefs 3 and 4 ends.

**In scope:** everything above.
**Out of scope:** automatically starting pons's test workflow (added once pons exists); public
sites on uat.
**Open questions:** whether a second create request should queue or be refused while uat exists.

## Why
Server-level changes must be tested before they reach production, but the test runs unmerged code.
A dedicated, confined key and separate state mean even a badly wrong branch can only break uat. The
reaper stops a forgotten test from eating the free allowance.

## Prompt for /specify
  Provide a throwaway uat environment that the owner can create or destroy with a button, from any
  branch, to test infrastructure changes on a real server before they reach production. It is built
  from exactly the same network and server building blocks as prod, in its own separate network, and
  it can never reach prod. It uses its own credential, confined to the uat compartment, and keeps its
  state in its own store that cannot be used to read prod. Pressing the button is the approval, so no
  extra click is needed. The server joins its own tunnel, is reachable over SSH only through
  Cloudflare Access, and has the same alarms as prod, sent to a separate low-priority channel. Only
  one uat exists at a time. An hourly job destroys any uat older than 3 hours, so a forgotten test
  never keeps costing money. On creation, the run lists what the configuration tool needs to reach
  the server. Once this exists, every server-level change must be tested here before merge. Each
  3-hour run costs about $0.06.
