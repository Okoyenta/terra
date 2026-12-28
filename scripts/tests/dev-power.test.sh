#!/usr/bin/env bash
# Table tests for scripts/dev-power.sh (spec 010 FR-008 to FR-012, FR-016; contracts/dev-power.md),
# with a stub `oci` that keeps the instance state and the alarm's suppressions in files. No cloud.
#   usage: bash scripts/tests/dev-power.test.sh
set -uo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$repo/scripts/dev-power.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0
failed=0

# --- The stub -----------------------------------------------------------------------------------
cat >"$work/oci" <<'STUB'
#!/usr/bin/env bash
# Args: --profile <p> <service> <resource> <verb> [...]. State lives in $STUB_DIR.
shift 2
d="$STUB_DIR"
echo "$*" >>"$d/calls.log"
arg() { local want="$1"; shift; while [[ $# -gt 0 ]]; do [[ "$1" == "$want" ]] && { echo "$2"; return; }; shift; done; }
case "$1 $2 $3" in
  "compute instance list") cat "$d/instances.json" ;;
  "monitoring alarm list") cat "$d/alarms.json" ;;
  "compute instance get")
    s="$(cat "$d/state")"
    printf '{"data":{"lifecycle-state":"%s"}}\n' "$s"
    case "$s" in STARTING) echo RUNNING >"$d/state" ;; STOPPING) echo STOPPED >"$d/state" ;; esac
    ;;
  "compute instance action")
    if [[ -f "$d/action_fails" ]]; then cat "$d/action_fails" >&2; exit 1; fi
    case "$(arg --action "$@")" in START) echo STARTING >"$d/state" ;; SOFTSTOP) echo STOPPING >"$d/state" ;; esac
    echo '{"data":{}}'
    ;;
  "monitoring alarm-suppression-collection list-alarm-suppressions")
    # list_style: json (default), prefixed (a text line before the JSON), empty-text (text when empty)
    style="$(cat "$d/list_style" 2>/dev/null || echo json)"
    if [[ "$style" == empty-text && ! -s "$d/suppressions" ]]; then echo "Query returned empty result, no output to show."; exit 0; fi
    if [[ "$style" == prefixed ]]; then echo "Notice: a line before the JSON"; fi
    jq -Rn '{data:{items:[inputs | select(length > 0) | split(" ") | {id: .[0], "time-suppress-until": .[1], "lifecycle-state": "ACTIVE"}]}}' <"$d/suppressions"
    ;;
  "monitoring alarm-suppression create")
    # OCI allows one alarm-wide suppression per alarm (found 2026-12-11).
    if [[ -s "$d/suppressions" ]]; then echo 'ServiceError: {"code": "InvalidParameter", "message": "Alarm level suppression already exists"}' >&2; exit 1; fi
    n=$(( $(cat "$d/seq") + 1 )); echo "$n" >"$d/seq"
    echo "sup-$n $(arg --time-suppress-until "$@")" >>"$d/suppressions"
    printf '{"data":{"id":"sup-%s"}}\n' "$n"
    ;;
  "monitoring alarm-suppression delete")
    id="$(arg --alarm-suppression-id "$@")"
    grep -v "^$id " "$d/suppressions" >"$d/s.tmp" || true; mv "$d/s.tmp" "$d/suppressions"
    ;;
  *) echo "stub: unexpected call: $*" >&2; exit 9 ;;
esac
STUB
chmod +x "$work/oci"

one_instance='{"data":[{"id":"ocid1.instance.dev","lifecycle-state":"STOPPED","freeform-tags":{"env":"dev"}}]}'
one_alarm='{"data":[{"id":"ocid1.alarm.dev-down","lifecycle-state":"ACTIVE"}]}'
NOW="2026-12-10T22:00:00Z"

# setup <state> [suppressions lines...]
setup() {
  export STUB_DIR="$work/case"
  rm -rf "$STUB_DIR"; mkdir -p "$STUB_DIR"
  echo "$1" >"$STUB_DIR/state"; shift
  echo "$one_instance" >"$STUB_DIR/instances.json"
  echo "$one_alarm" >"$STUB_DIR/alarms.json"
  echo 0 >"$STUB_DIR/seq"
  : >"$STUB_DIR/suppressions"
  for line in "$@"; do echo "$line" >>"$STUB_DIR/suppressions"; done
  : >"$STUB_DIR/calls.log"
}

run_script() { # action -> sets rc, out
  out="$(OCI_BIN="$work/oci" DEV_COMPARTMENT_ID=ocid1.compartment.dev DEV_POWER_POLL_SECONDS=0 \
    DEV_POWER_NOW="$NOW" DEV_POWER_GRACE_SECONDS=0 GITHUB_RUN_URL=https://example.test/run/1 bash "$script" "$1" 2>&1)"
  rc=$?
}

check() { # name, condition-command...
  local name="$1"; shift
  if "$@"; then passed=$((passed + 1)); else failed=$((failed + 1)); echo "FAIL $name"; echo "  out: $out" | head -3; sed 's/^/  call: /' "$STUB_DIR/calls.log"; fi
}

state_is() { [[ "$(cat "$STUB_DIR/state")" == "$1" ]]; }
rc_is() { [[ "$rc" == "$1" ]]; }
no_writes() { ! grep -qE 'instance action|alarm-suppression (create|delete)' "$STUB_DIR/calls.log"; }
suppressions_are() { [[ "$(cut -d' ' -f2 "$STUB_DIR/suppressions" | sort | tr '\n' ' ')" == "$1" ]]; }
# The suppression is created before the stop request: a deliberate stop is never unguarded.
suppress_before_action() {
  local c a
  c="$(grep -n 'alarm-suppression create' "$STUB_DIR/calls.log" | head -1 | cut -d: -f1)"
  a="$(grep -n 'instance action' "$STUB_DIR/calls.log" | head -1 | cut -d: -f1)"
  [[ -n "$c" && -n "$a" && "$c" -lt "$a" ]]
}

# --- Cases --------------------------------------------------------------------------------------

setup RUNNING
run_script stop
check "stop from RUNNING ends STOPPED, exit 0" bash -c "[[ $rc == 0 ]] && [[ \$(cat $STUB_DIR/state) == STOPPED ]]"
check "stop from RUNNING: one 89-day suppression" suppressions_are "2027-03-09T22:00:00Z "
check "stop from RUNNING: suppression before SOFTSTOP" suppress_before_action
check "stop from RUNNING: SOFTSTOP, not STOP" grep -q -- '--action SOFTSTOP' "$STUB_DIR/calls.log"

setup STOPPED "sup-old 2027-03-01T00:00:00Z"
run_script stop
check "stop when STOPPED with a long suppression: no write, exit 0" bash -c "[[ $rc == 0 ]] && ! grep -qE 'instance action|alarm-suppression (create|delete)' $STUB_DIR/calls.log"
check "stop when STOPPED: says already stopped" grep -q "already stopped" <<<"$out"

setup STOPPED "sup-old 2026-12-20T00:00:00Z"
run_script stop
check "stop when STOPPED with under 30 days left: renewed, old removed" suppressions_are "2027-03-09T22:00:00Z "
check "stop when STOPPED with a short suppression: no instance action" bash -c "! grep -q 'instance action' $STUB_DIR/calls.log"

setup STOPPED
run_script stop
check "stop when STOPPED with no suppression: one created, exit 0" bash -c "[[ $rc == 0 ]]"
check "stop when STOPPED with no suppression: 89 days" suppressions_are "2027-03-09T22:00:00Z "

setup STOPPED "sup-old 2027-03-01T00:00:00Z"
run_script start
check "start from STOPPED ends RUNNING, exit 0" bash -c "[[ $rc == 0 ]] && [[ \$(cat $STUB_DIR/state) == RUNNING ]]"
check "start: the suppression is removed once dev runs" suppressions_are ""
check "start: no suppression is created" bash -c "! grep -q 'alarm-suppression create' $STUB_DIR/calls.log"
delete_after_start() {
  local a d
  a="$(grep -n 'instance action' "$STUB_DIR/calls.log" | head -1 | cut -d: -f1)"
  d="$(grep -n 'alarm-suppression delete' "$STUB_DIR/calls.log" | head -1 | cut -d: -f1)"
  [[ -n "$a" && -n "$d" && "$a" -lt "$d" ]]
}
check "start: the suppression stays until after START" delete_after_start

setup RUNNING "sup-stale 2026-12-10T22:15:00Z"
run_script stop
check "stop with a leftover suppression: replaced, not collided, exit 0" bash -c "[[ $rc == 0 ]] && [[ \$(cat $STUB_DIR/state) == STOPPED ]]"
check "stop with a leftover suppression: one 89-day suppression" suppressions_are "2027-03-09T22:00:00Z "

setup STOPPED "sup-old 2027-03-01T00:00:00Z"
echo prefixed >"$STUB_DIR/list_style"
run_script stop
check "a text line before the JSON is skipped: long suppression seen, no write" bash -c "[[ $rc == 0 ]] && ! grep -qE 'alarm-suppression (create|delete)' $STUB_DIR/calls.log"

setup RUNNING
echo empty-text >"$STUB_DIR/list_style"
run_script stop
check "a text-only empty list reads as none: stop proceeds" bash -c "[[ $rc == 0 ]] && [[ \$(cat $STUB_DIR/state) == STOPPED ]]"

setup RUNNING
run_script start
already_running() { rc_is 0 && no_writes && grep -q "already running" <<<"$out"; }
check "start when RUNNING: no write, exit 0, says already running" already_running

setup STOPPING
run_script stop
check "stop while STOPPING settles to STOPPED without a second stop" bash -c "[[ $rc == 0 ]] && ! grep -q 'instance action' $STUB_DIR/calls.log"

setup STARTING
run_script start
check "start while STARTING settles to RUNNING without a second start" bash -c "[[ $rc == 0 ]] && ! grep -q 'instance action' $STUB_DIR/calls.log"

setup STOPPED
echo '{"data":[]}' >"$STUB_DIR/instances.json"
run_script start
check "no dev instance: exit 2" rc_is 2

setup STOPPED
echo '{"data":[{"id":"a","lifecycle-state":"STOPPED","freeform-tags":{"env":"dev"}},{"id":"b","lifecycle-state":"RUNNING","freeform-tags":{"env":"dev"}}]}' >"$STUB_DIR/instances.json"
run_script stop
check "two dev instances: exit 2, nothing written" bash -c "[[ $rc == 2 ]] && ! grep -qE 'instance action|alarm-suppression' $STUB_DIR/calls.log"

setup STOPPED
echo '{"data":[{"id":"a","lifecycle-state":"TERMINATED","freeform-tags":{"env":"dev"}},{"id":"ocid1.instance.dev","lifecycle-state":"STOPPED","freeform-tags":{"env":"dev"}}]}' >"$STUB_DIR/instances.json"
run_script start
check "a terminated instance is ignored" rc_is 0

setup RUNNING
echo '{"data":[]}' >"$STUB_DIR/alarms.json"
run_script stop
check "no dev-dev-down alarm: exit 2, dev not stopped" bash -c "[[ $rc == 2 ]] && [[ \$(cat $STUB_DIR/state) == RUNNING ]]"

setup STOPPED
echo 'ServiceError: {"code": "InternalError", "message": "Out of host capacity."}' >"$STUB_DIR/action_fails"
run_script start
check "out of capacity on start: exit 3" rc_is 3
check "out of capacity on start: says try later" grep -q "no Arm capacity" <<<"$out"

setup RUNNING
echo 'ServiceError: {"code": "NotAuthorizedOrNotFound"}' >"$STUB_DIR/action_fails"
run_script stop
check "failed stop request: exit 1" rc_is 1

setup RUNNING
run_script reboot
check "unknown action: exit 2, nothing called" bash -c "[[ $rc == 2 ]] && [[ ! -s $STUB_DIR/calls.log ]]"

# The workflow holds only the dev-operator environment (spec 010 FR-011, US5).
envs="$(grep -E '^\s*environment:' "$repo/.github/workflows/dev.yml" 2>/dev/null | sed -E 's/.*environment:\s*//' | sort -u)"
out="$envs"
check "dev.yml uses only the dev-operator environment" bash -c "[[ '$envs' == 'dev-operator' ]]"
check "dev.yml reads no repository secret outside its environment" bash -c "! grep -qE 'secrets\.(CLOUDFLARE|TF_|OCI_CI|BETTERUPTIME)' $repo/.github/workflows/dev.yml"
# The owner runs dev non-stop (spec 010, session 2026-12-28): no scheduled stop.
check "dev.yml has no schedule" bash -c "! grep -qE '^\s*schedule:' $repo/.github/workflows/dev.yml"

# The workflows run these scripts directly: they must be committed executable (a Windows checkout
# drops the bit; the first dev apply failed with "Permission denied", 2026-12-11).
if git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then
  for s in scripts/dev-power.sh scripts/dev-first-boot.sh; do
    out="$(git -C "$repo" ls-files -s "$s")"
    check "$s is committed executable" grep -q '^100755 ' <<<"$out"
  done
fi

echo "dev-power: $passed passed, $failed failed"
(( failed == 0 ))
