# Brief 3: Prod network

## Goal
Give production a private network that nothing on the internet can reach, built as a module that
uat and dev reuse unchanged so tests on uat exercise production code.

## What
- A prod network (10.10.0.0/16) with private app (10.10.1.0/24) and data (10.10.2.0/24) subnets,
  and no internet gateway.
- Outbound traffic through a NAT gateway; Oracle services through a service gateway.
- Network security groups:
  - `internal`: all TCP between prod servers
  - `mysql`: port 3306 from the app and workers servers only
- The VCN's default security list taken over and emptied, removing OCI's built-in
  SSH-from-anywhere rule.
- The OCI Bastion service enabled for break-glass access, with no standing sessions.
- Automated tests: no internet gateway, no inbound rule from the internet, an empty default list,
  and bad address ranges rejected.
- The prod stack joins the weekly drift check.
- A recorded exception: briefs 3 and 4 skip the uat test because prod runs nothing yet. The
  exception ends when brief 5 lands.

**In scope:** everything above.
**Out of scope:** servers, tunnels and DNS (brief 4); MySQL (brief 6).
**Open questions:** none. Gateway costs are expected to be zero and will be confirmed during
planning.

## Why
A server with nothing listening on the internet cannot be attacked from it. OCI's default security
list silently opens SSH to the world, which breaks the zero-exposure rule even without an internet
gateway. Building this once as a shared module keeps every environment the same.

## Prompt for /specify
Create the production network as a reusable building block that the uat and dev environments will
use unchanged. It is a private network with an app subnet and a data subnet and no route in from
the internet. Servers go out to the internet through NAT and reach Oracle services privately. Prod
servers may talk to each other freely, and the managed database accepts connections only from the
app and workers servers. The cloud's default security rules, which open SSH to the whole internet,
must be taken over and emptied. A break-glass bastion service is enabled, with no standing
sessions. Automated tests prove there is no internet entry point, no inbound rule from the
internet, and that invalid address ranges are rejected. The prod environment joins the weekly
drift check. Because prod runs nothing yet, this brief and the next carry a recorded exception from
the uat test rule, which ends when the uat environment exists. The cost is zero.
