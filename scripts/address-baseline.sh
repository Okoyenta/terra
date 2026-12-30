#!/usr/bin/env bash
# How each address answers right now, for comparing before and after a change to routes or records (spec
# 017 SC-002, research R9). Read-only: one GET of / per name over HTTPS, no login.
#
#   usage: scripts/address-baseline.sh < names.txt > before.txt      (later: diff before.txt after.txt)
#
# Reads host names, one per line; empty lines and # comments are skipped. Prints, sorted, one line per
# name: "<name> <status> <redirect host>". The status is 000 when the name does not resolve or answer, and
# the redirect host is - without a redirect. Only the host of a redirect is kept: the rest changes with
# every request. Exit 0: printed. 2: no names, or a line that is not a host name.
set -euo pipefail

names="$(tr -d '\r' | sed -E 's/#.*//; s/^[[:space:]]+//; s/[[:space:]]+$//' | sed '/^$/d' | sort -u)"
[[ -n "$names" ]] || { echo "address-baseline: no names on standard input" >&2; exit 2; }
if bad="$(grep -vE '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$' <<<"$names")"; then
  echo "address-baseline: not a host name: $bad" >&2
  exit 2
fi

probe() {
  local answer status target
  answer="$(curl -s -o /dev/null --max-time 20 -w '%{http_code} %{redirect_url}' "https://$1/")" || true
  status="${answer%% *}"
  target="$(sed -E 's#^[a-z]+://([^/:?]+).*#\1#' <<<"${answer#* }")"
  echo "$1 ${status:-000} ${target:--}"
}
export -f probe

xargs -P 10 -I{} bash -c 'probe "$1"' _ {} <<<"$names" | sort
