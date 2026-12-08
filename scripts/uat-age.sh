#!/usr/bin/env bash
# How old is the uat? Judged from OCI's own creation time of the VCNs and instances in ai/uat, which
# a branch cannot rewrite, unlike its created_at tag or output (spec 005 research R6, FR-003).
#
#   usage: scripts/uat-age.sh compartment <tenancy ocid>        print the OCID of ai/uat
#          scripts/uat-age.sh list <ai/uat ocid>                "<kind> <name> <time-created>" per line
#          scripts/uat-age.sh decide <now> [<time-created>...]  nothing | keep | expired
#
# `decide` is pure, so scripts/tests/uat-age.test.sh tests every rule without a cloud:
#   no times -> nothing; any older than 3 h, unparseable, or more than 5 min in the future -> expired
#   (a branch cannot exempt itself, and clock skew is allowed for); otherwise -> keep.
# `list` and `compartment` read OCI with the CI profile (uat.yml, uat-reaper.yml).
set -euo pipefail

max_age_s=$((3 * 3600))
skew_s=300

epoch() { # ISO-8601 -> seconds; fails on anything date cannot read
  [[ -n "$1" ]] || return 1
  date -u -d "$1" +%s 2>/dev/null
}

decide() {
  local now_s t s
  now_s="$(epoch "${1:-}")" || { echo "error: cannot read now '${1:-}'" >&2; return 2; }
  shift
  if [[ $# -eq 0 ]]; then
    echo nothing
    return 0
  fi
  for t in "$@"; do
    if ! s="$(epoch "$t")"; then
      echo expired
      echo "creation time '$t' cannot be read: treated as expired"
      return 0
    fi
    if (( s > now_s + skew_s )); then
      echo expired
      echo "creation time $t is in the future: treated as expired"
      return 0
    fi
    if (( now_s - s > max_age_s )); then
      echo expired
      echo "created $t, more than 3 hours ago"
      return 0
    fi
  done
  echo keep
  echo "every uat resource is younger than 3 hours"
}

oci_() { oci --profile "${OCI_CLI_PROFILE:-CI}" "$@"; }

compartment() { # tenancy -> ai/uat
  local ai
  ai="$(oci_ iam compartment list --compartment-id "$1" --name ai --lifecycle-state ACTIVE --query 'data[0].id' --raw-output)"
  oci_ iam compartment list --compartment-id "$ai" --name uat --lifecycle-state ACTIVE --query 'data[0].id' --raw-output
}

list() { # ai/uat -> live VCNs and instances with their OCI creation time
  local c="$1"
  oci_ network vcn list --compartment-id "$c" --all \
    --query 'data[?"lifecycle-state"!=`TERMINATED`].[`vcn`, "display-name", "time-created"]' --output json |
    jq -r '.[]? | @tsv' | tr '\t' ' '
  oci_ compute instance list --compartment-id "$c" --all \
    --query 'data[?"lifecycle-state"!=`TERMINATED`].[`instance`, "display-name", "time-created"]' --output json |
    jq -r '.[]? | @tsv' | tr '\t' ' '
}

cmd="${1:-}"
shift || true
case "$cmd" in
  decide) decide "$@" ;;
  list) list "${1:?ai/uat compartment OCID required}" ;;
  compartment) compartment "${1:?tenancy OCID required}" ;;
  *)
    echo "usage: $0 compartment <tenancy> | list <ai/uat ocid> | decide <now> [<time>...]" >&2
    exit 2
    ;;
esac
