#!/usr/bin/env bash
# After a dev apply, stop a newly created (or replaced) dev server once its first boot is done
# (spec 010 FR-008, research R2). The first boot reads the tunnel token and installs cloudflared;
# stopping before it finishes could leave the server without its tunnel, so the script waits until
# Cloudflare reports the dev tunnel healthy (at most 20 minutes), then stops the server with
# scripts/dev-power.sh, which also suppresses its down alarm. If the tunnel never turns healthy the
# server is stopped anyway and the run fails, pointing to runbook tunnel-down.
#
#   usage: scripts/dev-first-boot.sh <actions> <tunnel id>
#          <actions>: the saved plan's actions for module.server["dev"].oci_core_instance.this,
#          comma-separated (apply.yml extracts them; the plan's JSON is never written out, since it
#          holds secret values). Anything containing "create" (create or replace) triggers the stop.
#   needs: CLOUDFLARE_API_TOKEN, CLOUDFLARE_ACCOUNT_ID, and what scripts/dev-power.sh needs.
#   exit:  0 nothing to do, or stopped after a healthy first boot; 1 stopped without a healthy
#          tunnel, or the stop failed.
set -euo pipefail

actions="${1-}"
tunnel_id="${2:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
power="${DEV_POWER_BIN:-$here/dev-power.sh}"
curl_="${CURL_BIN:-curl}"
poll_s="${DEV_FIRST_BOOT_POLL_SECONDS:-30}"
limit_s="${DEV_FIRST_BOOT_LIMIT_SECONDS:-1200}"

if [[ ",$actions," != *",create,"* ]]; then
  echo "dev server not created by this apply ($actions); its running state is left as it is"
  exit 0
fi

: "${tunnel_id:?tunnel id required}" "${CLOUDFLARE_API_TOKEN:?}" "${CLOUDFLARE_ACCOUNT_ID:?}"

status() {
  "$curl_" -fsS -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
    "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/cfd_tunnel/$tunnel_id" |
    jq -r '.result.status // "unknown"'
}

healthy=0
waited=0
while :; do
  s="$(status || echo unreachable)"
  if [[ "$s" == healthy ]]; then
    healthy=1
    break
  fi
  if (( waited >= limit_s )); then
    break
  fi
  sleep "$poll_s"
  waited=$((waited + (poll_s > 0 ? poll_s : 1)))
done

if (( healthy )); then
  echo "dev tunnel healthy: first boot done; stopping dev (stopped by default, spec 010 FR-008)"
  "$power" stop
  exit 0
fi

echo "dev tunnel not healthy after ${limit_s}s (last status: $s); stopping dev anyway" >&2
"$power" stop || true
echo "error: the dev server's first boot did not bring its tunnel up; see docs/runbook.md#tunnel-down" >&2
exit 1
