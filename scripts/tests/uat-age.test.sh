#!/usr/bin/env bash
# Table test of scripts/uat-age.sh `decide` (spec 005 research R6, US4; contracts/uat-workflows.md).
# No cloud: each case is (now, creation times...) -> nothing | keep | expired.
#   usage: bash scripts/tests/uat-age.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../uat-age.sh"

now="2026-12-08T13:00:00Z"
pass=0
fail=0

case_() { # name, want, times...
  local name="$1" want="$2"
  shift 2
  local got
  got="$(bash "$script" decide "$now" "$@" 2>/dev/null | head -1 || true)"
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL $name: want '$want', got '$got'" >&2
  fi
}

case_ "no uat"                               nothing
case_ "2 h 59 min old is kept"               keep    "2026-12-08T10:01:00Z"
case_ "exactly 3 h old is kept"              keep    "2026-12-08T10:00:00Z"
case_ "3 h 01 min old is expired"            expired "2026-12-08T09:59:00Z"
case_ "OCI's own format is read"             keep    "2026-12-08T12:00:00.123000+00:00"
case_ "OCI's own format, old, is expired"    expired "2026-12-08T09:00:00.123000+00:00"
case_ "one young and one old is expired"     expired "2026-12-08T12:30:00Z" "2026-12-08T08:00:00Z"
case_ "two young are kept"                   keep    "2026-12-08T12:30:00Z" "2026-12-08T11:00:00Z"
case_ "unparseable is expired"               expired "yesterday-ish"
case_ "empty value is expired"               expired ""
case_ "10 min in the future is expired"      expired "2026-12-08T13:10:00Z"
case_ "4 min in the future is kept (skew)"   keep    "2026-12-08T13:04:00Z"

# A bad `now` must never read as "keep".
got="$(bash "$script" decide "not-a-time" "2026-12-08T12:30:00Z" 2>/dev/null | head -1 || true)"
if [[ "$got" == "keep" ]]; then fail=$((fail + 1)); echo "FAIL bad now kept a uat" >&2; else pass=$((pass + 1)); fi

echo "uat-age: $pass passed, $fail failed"
(( fail == 0 ))
