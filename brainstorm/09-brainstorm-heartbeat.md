# Brief 9: Monitoring heartbeat

## Goal
Make sure the owner finds out when the self-hosted monitoring stack itself dies, by having an
outside service notice its silence.

## What
- A Better Stack heartbeat that expects a ping from Alertmanager every minute, with a 5-minute
  grace period. It is **created paused**.
- The heartbeat URL stored in the prod secret vault for pons, with terra outputting only the secret
  id.
- A one-line follow-up change to unpause it once pings arrive.

**In scope:** everything above.
**Out of scope:** a public status page (deferred until there are users); Alertmanager
configuration (pons).
**Open questions:** none.

## Why
A monitoring stack cannot report its own death. Without an outside heartbeat, a dead `workers`
server silences every alert at once. Creating it paused avoids a flood of false alarms before pons
starts sending pings.

## Prompt for /specify
Provide an outside heartbeat check that alerts the owner when the self-hosted monitoring system
stops reporting, because a monitoring system cannot warn about its own failure. It expects a signal
every minute and alerts after 5 minutes of silence. It is created paused, so it does not raise
false alarms before the monitoring system is installed, and it is switched on by a small follow-up
change once signals arrive. Its address is delivered to the configuration tool through the prod
secret store. A public status page is out of scope until there are users. The cost is zero.
