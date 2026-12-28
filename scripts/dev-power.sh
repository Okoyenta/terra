#!/usr/bin/env bash
# Start or stop the dev server (spec 010 FR-008 to FR-012, FR-016; contracts/dev-power.md). Used by
# dev.yml (the start and stop buttons) with the dev-operator credential, and by apply.yml after a
# dev apply creates the server (research R2).
#
#   usage: scripts/dev-power.sh start|stop
#   needs: OCI CLI profile $OCI_CLI_PROFILE (default CI); DEV_COMPARTMENT_ID (OCID of ai/dev, not
#          secret: dev-operator cannot list compartments, so it is given, not looked up);
#          optional GITHUB_RUN_URL (named in the suppression's description).
#   exit:  0 done or nothing to do; 1 an OCI call failed or timed out; 2 not exactly one dev-dev
#          instance or dev-dev-down alarm; 3 no Arm capacity to start.
#
# A deliberate stop must not raise "down" (FR-016): before stopping, the script suppresses the
# dev-dev-down alarm for 89 days (OCI allows at most 90 days from now); a stop on a stopped dev renews
# it when under 30 days remain (no run renews it by itself since the nightly stop was removed on
# 2026-12-28: a dev left stopped past 89 days needs one more press of stop). A start removes it once dev has
# run for a grace period (10 minutes), while the agent's first samples arrive. OCI allows one
# alarm-wide suppression per alarm and cannot update one (found 2026-12-11), so a renewal deletes the
# old one and creates the new one at once: a gap of seconds. The alarm itself is never changed, so
# Terraform sees no drift (research R3). The running state is never written to configuration.
set -euo pipefail

action="${1:-}"
[[ "$action" == start || "$action" == stop ]] || { echo "usage: $0 start|stop" >&2; exit 2; }

: "${DEV_COMPARTMENT_ID:?DEV_COMPARTMENT_ID (OCID of ai/dev) is required}"
profile="${OCI_CLI_PROFILE:-CI}"
poll_s="${DEV_POWER_POLL_SECONDS:-15}"
now_iso="${DEV_POWER_NOW:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"
run_url="${GITHUB_RUN_URL:-a manual run}"

instance_name="dev-dev"
alarm_name="dev-dev-down"
standing_days=89
renew_below_days=30
start_grace_s="${DEV_POWER_GRACE_SECONDS:-600}"

oci_() { "${OCI_BIN:-oci}" --profile "$profile" "$@"; }

now_s="$(date -u -d "$now_iso" +%s)"
iso_in() { date -u -d "@$((now_s + $1))" +%Y-%m-%dT%H:%M:%SZ; } # seconds from now -> ISO-8601

# --- The one dev server and its down alarm ------------------------------------------------------

instances="$(oci_ compute instance list -c "$DEV_COMPARTMENT_ID" --display-name "$instance_name" --all)" ||
  { echo "error: could not list instances in ai/dev" >&2; exit 1; }
ids="$(jq -r '[.data // [] | .[] | select(.["lifecycle-state"] != "TERMINATED" and .["freeform-tags"].env == "dev")] | .[].id' <<<"$instances")"
count="$(grep -c . <<<"$ids" || true)"
if [[ "$count" -ne 1 ]]; then
  echo "error: expected one $instance_name instance in ai/dev, found $count" >&2
  exit 2
fi
instance_id="$ids"

alarms="$(oci_ monitoring alarm list -c "$DEV_COMPARTMENT_ID" --display-name "$alarm_name" --all)" ||
  { echo "error: could not list alarms in ai/dev" >&2; exit 1; }
alarm_ids="$(jq -r '[.data // [] | .[] | select(.["lifecycle-state"] != "DELETED")] | .[].id' <<<"$alarms")"
count="$(grep -c . <<<"$alarm_ids" || true)"
if [[ "$count" -ne 1 ]]; then
  echo "error: expected one $alarm_name alarm in ai/dev, found $count" >&2
  exit 2
fi
alarm_id="$alarm_ids"

state() {
  oci_ compute instance get --instance-id "$instance_id" | jq -r '.data["lifecycle-state"]'
}

# Waits until the instance reaches $1, at most $2 seconds; transitional states just wait.
wait_for() {
  local want="$1" limit="$2" waited=0 s
  while :; do
    s="$(state)" || { echo "error: could not read the instance state" >&2; exit 1; }
    [[ "$s" == "$want" ]] && return 0
    if (( waited >= limit )); then
      echo "error: dev is $s, not $want, after ${limit}s" >&2
      exit 1
    fi
    sleep "$poll_s"
    waited=$((waited + (poll_s > 0 ? poll_s : 1)))
  done
}

# Settles a transitional state first (STARTING, STOPPING, ...), so the rule below sees RUNNING or
# STOPPED; anything else (PROVISIONING after a fresh create) is waited for as well.
current="$(state)" || { echo "error: could not read the instance state" >&2; exit 1; }
waited=0
while [[ "$current" != RUNNING && "$current" != STOPPED ]]; do
  if (( waited >= 1200 )); then
    echo "error: dev stayed $current for 20 minutes" >&2
    exit 1
  fi
  sleep "$poll_s"
  waited=$((waited + (poll_s > 0 ? poll_s : 1)))
  current="$(state)" || { echo "error: could not read the instance state" >&2; exit 1; }
done

# --- Suppressions on dev-dev-down ---------------------------------------------------------------

# "<id> <time-suppress-until>" for each active suppression. Fails loudly on output it cannot read:
# treating it as "none" made a renewal collide with the existing suppression (2026-12-11). Anything
# printed before the JSON is skipped; output with no JSON at all is read as an empty list.
suppressions() {
  local raw json
  # The list lives under `alarm-suppression-collection`, not `alarm-suppression` (CLI reference;
  # the wrong group answered with its usage text, 2026-12-11). --level ALARM: alarm-wide ones, which
  # some tools leave out by default. One alarm holds at most one, far under the default page of 1000.
  raw="$(oci_ monitoring alarm-suppression-collection list-alarm-suppressions --alarm-id "$alarm_id" --level ALARM 2>&1)" ||
    { echo "error: suppression list failed: $(head -c 300 <<<"$raw" | tr '
' ' ')" >&2; return 1; }
  json="${raw#"${raw%%\{*}"}"
  if [[ -z "$json" ]]; then
    if [[ -n "${raw//[[:space:]]/}" ]]; then echo "note: no JSON in the suppression list: $(head -c 120 <<<"$raw")" >&2; fi
    return 0
  fi
  jq -r '(.data.items? // .data // []) | .[] | select(.["lifecycle-state"] == "ACTIVE") | "\(.id) \(.["time-suppress-until"])"' <<<"$json" ||
    { echo "error: unreadable suppression list: $(head -c 120 <<<"$raw")" >&2; return 1; }
}

remove_all() { # $1: the current list from suppressions()
  local id until
  while read -r id until; do
    if [[ -z "$id" ]]; then continue; fi
    oci_ monitoring alarm-suppression delete --alarm-suppression-id "$id" --force >/dev/null || return 1
  done <<<"$1"
}

# Replaces whatever suppression exists with one lasting $1 seconds from now.
suppress_for() {
  local list
  list="$(suppressions)" || { echo "error: could not list suppressions on $alarm_name" >&2; exit 1; }
  remove_all "$list" || { echo "error: could not remove the old suppression" >&2; exit 1; }
  oci_ monitoring alarm-suppression create     --alarm-suppression-target "{\"targetType\":\"ALARM\",\"alarmId\":\"$alarm_id\"}"     --level ALARM     --display-name "dev-power-$action"     --description "dev $action by $run_url (spec 010 research R3)"     --time-suppress-from "$now_iso"     --time-suppress-until "$(iso_in "$1")" >/dev/null || { echo "error: could not suppress $alarm_name" >&2; exit 1; }
}

# --- Actions ------------------------------------------------------------------------------------

if [[ "$action" == stop ]]; then
  if [[ "$current" == STOPPED ]]; then
    list="$(suppressions)" || { echo "error: could not list suppressions on $alarm_name" >&2; exit 1; }
    longest=0
    while read -r id until; do
      if [[ -z "$id" ]]; then continue; fi
      u="$(date -u -d "$until" +%s 2>/dev/null || echo 0)"
      if (( u > longest )); then longest="$u"; fi
    done <<<"$list"
    if (( longest < now_s + renew_below_days * 86400 )); then
      suppress_for $((standing_days * 86400))
      echo "dev already stopped; down-alarm suppression renewed until $(iso_in $((standing_days * 86400)))"
    else
      echo "dev already stopped"
    fi
    exit 0
  fi
  suppress_for $((standing_days * 86400))
  oci_ compute instance action --instance-id "$instance_id" --action SOFTSTOP >/dev/null ||
    { echo "error: the stop request failed" >&2; exit 1; }
  wait_for STOPPED 1200
  echo "dev stopped"
  exit 0
fi

# start: the standing suppression stays until dev has run for the grace period, then goes.
if [[ "$current" == RUNNING ]]; then
  echo "dev already running"
  exit 0
fi
if ! out="$(oci_ compute instance action --instance-id "$instance_id" --action START 2>&1)"; then
  if grep -qiE 'out of (host )?capacity|OutOfCapacity|InternalError.*capacity' <<<"$out"; then
    echo "error: no Arm capacity to start dev; try again later (runbook dev-power-failed)" >&2
    exit 3
  fi
  echo "error: the start request failed: $(head -c 300 <<<"$out")" >&2
  exit 1
fi
wait_for RUNNING 900
echo "dev running; the down alarm is re-armed in $((start_grace_s / 60)) minutes"
sleep "$start_grace_s"
list="$(suppressions)" || { echo "error: could not list suppressions on $alarm_name" >&2; exit 1; }
remove_all "$list" || { echo "error: could not remove the suppression; dev runs with its down alarm silenced (runbook dev-power-failed)" >&2; exit 1; }
echo "dev running; down alarm re-armed"
