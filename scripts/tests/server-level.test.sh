#!/usr/bin/env bash
# Table test of scripts/server-level.sh `match` (spec 005 research R10, US7): which changed paths make
# a pull request server-level, so that it needs a uat run before merge.
#   usage: bash scripts/tests/server-level.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../server-level.sh"
pass=0
fail=0

case_() { # name, want (match|none), paths...
  local name="$1" want="$2" got
  shift 2
  if [[ -n "$(bash "$script" match "$@")" ]]; then got=match; else got=none; fi
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL $name: want $want, got $got" >&2
  fi
}

case_ "server module"                 match modules/server/main.tf
case_ "boot step"                     match modules/server/cloud-init.sh.tftpl
case_ "firewall rules"                match modules/network/nsg.tf
case_ "uat stack"                     match stacks/uat/main.tf
case_ "one of several"                match docs/runbook.md modules/network/main.tf
case_ "global stack"                  none  stacks/global/budget.tf
case_ "docs"                          none  docs/runbook.md
case_ "prefix boundary"               none  modules/servers-old/x.tf
case_ "network-like name"             none  modules/networking/main.tf
case_ "nothing changed"               none

echo "server-level: $pass passed, $fail failed"
(( fail == 0 ))
