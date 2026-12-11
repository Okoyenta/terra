#!/usr/bin/env bash
# Table tests for scripts/dev-first-boot.sh (spec 010 FR-008, research R2), with stub curl and
# dev-power. No cloud.
#   usage: bash scripts/tests/dev-first-boot.test.sh
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$repo/scripts/dev-first-boot.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0
failed=0

# curl stub: prints the next status from $work/statuses (one per line; the last one repeats).
cat >"$work/curl" <<'STUB'
#!/usr/bin/env bash
d="$STUB_DIR"
n=$(( $(cat "$d/n") + 1 )); echo "$n" >"$d/n"
s="$(sed -n "${n}p" "$d/statuses")"; [[ -z "$s" ]] && s="$(tail -1 "$d/statuses")"
printf '{"result":{"status":"%s"}}\n' "$s"
STUB
cat >"$work/power" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$STUB_DIR/power.log"
STUB
chmod +x "$work/curl" "$work/power"

setup() { # statuses...
  export STUB_DIR="$work/case"
  rm -rf "$STUB_DIR"; mkdir -p "$STUB_DIR"
  echo 0 >"$STUB_DIR/n"; : >"$STUB_DIR/power.log"
  printf '%s\n' "$@" >"$STUB_DIR/statuses"
}

run_script() { # actions
  out="$(CURL_BIN="$work/curl" DEV_POWER_BIN="$work/power" DEV_FIRST_BOOT_POLL_SECONDS=0 \
    DEV_FIRST_BOOT_LIMIT_SECONDS=5 CLOUDFLARE_API_TOKEN=t CLOUDFLARE_ACCOUNT_ID=a \
    bash "$script" "$1" tunnel-id 2>&1)"
  rc=$?
}

check() {
  local name="$1"; shift
  if "$@"; then passed=$((passed + 1)); else failed=$((failed + 1)); echo "FAIL $name (rc=$rc)"; echo "  $out" | head -3; fi
}
stopped_once() { [[ "$(cat "$STUB_DIR/power.log")" == "stop" ]]; }
not_stopped() { [[ ! -s "$STUB_DIR/power.log" ]]; }

setup inactive healthy
run_script create
check "create, tunnel healthy at the 2nd poll: stopped, exit 0" bash -c "[[ $rc == 0 ]]"
check "create, tunnel healthy: stop called once" stopped_once

setup inactive
run_script create
check "create, never healthy: still stopped" stopped_once
names_runbook() { [[ "$rc" == 1 ]] && grep -q tunnel-down <<<"$out"; }
check "create, never healthy: exit 1 naming tunnel-down" names_runbook

setup healthy
run_script "delete,create"
check "replace (delete,create): stopped" stopped_once

setup healthy
run_script "create,delete"
check "replace (create,delete): stopped" stopped_once

setup healthy
run_script update
check "in-place update: not stopped, exit 0" bash -c "[[ $rc == 0 ]] && [[ ! -s $STUB_DIR/power.log ]]"

setup healthy
run_script ""
check "no dev instance change: not stopped, exit 0" bash -c "[[ $rc == 0 ]] && [[ ! -s $STUB_DIR/power.log ]]"

setup healthy
run_script "no-op"
check "no-op: not stopped" not_stopped

echo "dev-first-boot: $passed passed, $failed failed"
(( failed == 0 ))
