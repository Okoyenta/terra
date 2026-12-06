# Brief 4: First prod servers

## Goal
Run the two production servers inside the free allowance, reachable only through Cloudflare. The
owner and CI can SSH in through Access, the public sites route to the app server, and the owner is
alerted when a server, tunnel or site goes down.

## What
- A server module. `app` (1 core, 6 GB, 47 GB disk) and `workers` (1 core, 6 GB, 100 GB disk) are
  defined in a single servers map, which is the only place to add, remove or resize servers.
- All servers are Ampere A1 on Ubuntu 24.04 Arm, with no public IP and the legacy metadata endpoint
  off.
- **A free-tier guard:** the plan fails if servers exceed 2 cores, 12 GB of memory or 200 GB of
  disk.
- One Cloudflare Tunnel per server. Tokens are stored in a prod secret vault, and each server reads
  its token at boot with its own identity, so no credential is placed in boot data.
- Hostnames:
  - `ssh-app`, `ssh-workers` and `grafana` behind Cloudflare Access (owner's email for people, a
    service token for CI)
  - `appliedintelligent.com` and `staging.appliedintelligent.com` repointed to the app tunnel
- Alerting in the same change:
  - OCI alarms per server (down, CPU, memory) through a notifications topic
  - a Cloudflare tunnel-disconnected alert
  - Better Stack uptime monitors for the public sites
- Automatic retries when Oracle reports no Arm capacity.
- Tests: the guard rejects oversized servers; no public IP; legacy metadata off; required tags
  present.
- Checks after apply:
  - SSH through Access works
  - a temporary test page responds through the tunnel
  - uat and dev servers cannot read prod tokens

**In scope:** everything above; the prod-wide secret read rule is added to bootstrap.
**Out of scope:** software on the servers (pons); MySQL (brief 6); the heartbeat (brief 9).
**Open questions:**
- The Better Stack API credential needed.
- Whether the home region has more than one availability domain, which matters for capacity
  retries.
- A constitution amendment to close the tunnel-token exception now that tokens live in a vault.

## Why
These are the servers the business runs on. They must cost nothing, expose nothing, and never
break silently. Keeping tokens out of boot data closes a known credential leak path. Building
alerting with the servers, rather than later, means nothing runs unwatched. The existing sites
have no users, so they can be repointed directly.

## Prompt for /specify
Create the two production servers, app and workers, sized from a single servers list that is the
only place servers are added, removed or resized. The plan must refuse any change that takes the
servers beyond the free allowance of 2 cores, 12 GB of memory and 200 GB of disk. No server has a
public address or accepts connections from the internet. Each server joins its own Cloudflare
tunnel using a token that it fetches at boot from a prod secret store using its own identity, so no
credential sits in its boot data. The owner and CI reach SSH, and the monitoring dashboard, only
through Cloudflare Access: the owner's email for people, a service token for CI. The main site and
staging site names point to the app server's tunnel; nobody uses them yet. Every server gets down,
CPU and memory alarms, every tunnel gets a disconnect alert, and every public site gets an outside
uptime monitor, all in this same change. Creation retries automatically when the provider has no
capacity. Tests prove that oversized servers are rejected, that no server is public and that
required tags are present. Checks after apply prove that SSH through Access works, that a test page
responds through the tunnel, and that non-prod servers cannot read prod tokens. The cost is zero.
