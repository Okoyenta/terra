#!/usr/bin/env bash
# Table test of scripts/registry-cleanup.sh (spec 015 US5, FR-011, FR-014; data-model.md Clean-up rule).
# No cloud: a fake `oci` on PATH serves a recorded listing from scripts/tests/fixtures/registry and logs
# every delete. Also checks that .github/workflows/registry-cleanup.yml keeps its schedule and limits.
#   usage: bash scripts/tests/registry-cleanup.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$root/scripts/registry-cleanup.sh"
fixtures="$root/scripts/tests/fixtures/registry"
workflow="$root/.github/workflows/registry-cleanup.yml"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat > "$work/oci" <<'STUB'
#!/usr/bin/env bash
# Serves $FIXTURE: `image list` gives summaries, `image get` the full image, `image delete` is logged.
echo "oci $*" >> "$STUB_LOG"
jq() { command jq "$@" | tr -d '\r'; }
[[ "${STUB_FAIL:-}" == "$3 $4" ]] && { echo "ServiceError: 500" >&2; exit 1; }
id=""; prev=""
for a in "$@"; do [[ "$prev" == --image-id ]] && id="$a"; prev="$a"; done
case "$3 $4" in
  "image list") jq '{data: {items: [.[] | {id, "repository-name", digest, "lifecycle-state", "time-created", version: (.versions[0].version // null)}]}}' "$FIXTURE" ;;
  "image get") jq --arg id "$id" '{data: (.[] | select(.id == $id))}' "$FIXTURE" ;;
  "image delete") echo "DELETE $id" >> "$STUB_LOG" ;;
  *) echo "unexpected: $*" >&2; exit 3 ;;
esac
STUB
chmod +x "$work/oci"

pass=0
failed=0
fail() {
  echo "FAIL: $1" >&2
  failed=$((failed + 1))
}

run() { # fixture, extra args...; sets $code, $out, $deleted (sorted short ids, space separated)
  # The list pons's version files protect: $PROTECTED's lines, none by default.
  local fixture="$1"
  shift
  : > "$work/log"
  printf '%s' "${PROTECTED:-}" > "$work/protected"
  set +e
  out="$(PATH="$work:$PATH" FIXTURE="$fixtures/$fixture" STUB_LOG="$work/log" NOW="2026-12-15T00:00:00Z" \
    KEEP_NEWEST="${KEEP_NEWEST:-5}" MIN_AGE_DAYS="${MIN_AGE_DAYS:-30}" UNLABELLED_DAYS="${UNLABELLED_DAYS:-7}" \
    MAX_DELETIONS="${MAX_DELETIONS:-20}" bash "$script" --protected "$work/protected" "$@" ocid1.compartment.oc1..mockprod 2>&1)"
  code=$?
  set -e
  deleted="$(sed -n 's/^DELETE ocid1\.containerimage\.oc1\.eu-frankfurt-1\.//p' "$work/log" | sort | tr '\n' ' ')"
}

expect() { # name, want-code, want-deleted
  if [[ "$code" == "$2" && "$deleted" == "$3" ]]; then
    pass=$((pass + 1))
  else
    fail "$1: exit $code (want $2), deleted '$deleted' (want '$3')"
    printf '%s\n' "$out" >&2
  fi
}

# --- The rule (data-model.md Clean-up rule items 1-4) ---------------------------------------------
run main.json
expect "main" 0 "r3 r4 r5 u1 "
grep -q 'r1.*keep.*deploy label' <<<"$out" || fail "main: the prod version pulled a year ago must be kept for its deploy label"
grep -q 'r2.*keep.*deploy label' <<<"$out" || fail "main: prod-previous must be kept"
grep -q 'r6.*keep.*newest' <<<"$out" || fail "main: r6 is among the newest 5"
grep -q 'u2.*keep.*unlabelled' <<<"$out" || fail "main: a young unlabelled image is kept"
! grep -q 'other/app' <<<"$out" || fail "main: a repository outside fabrica/ was considered"

run index.json
expect "repository with an index keeps unlabelled images" 0 "r3 r4 r5 r6 "

run no-media-type.json
expect "unknown media type keeps unlabelled images" 0 "r3 r4 r5 "

MIN_AGE_DAYS=0 run main.json
expect "min age 0 (quickstart proof 12)" 0 "r3 r4 r5 u1 "

run main.json --dry-run
expect "dry run deletes nothing" 0 ""
grep -q 'r3.*delete' <<<"$out" || fail "dry run: the decisions are still printed"

# --- What pons's version files name is kept (pons contract registry-cleanup.md) -----------------
PROTECTED=$'fabrica/pons-test sha256:000000r3 prod previous\nfabrica/pons-test sha256:000000r4 staging current\n' \
  run main.json
expect "versions pons names are kept, however old" 0 "r5 u1 "
grep -q 'r3.*keep.*named by pons (prod previous)' <<<"$out" || fail "pons: r3 must be kept as prod's previous version"
grep -q 'r4.*keep.*named by pons (staging current)' <<<"$out" || fail "pons: r4 must be kept as staging's version"

PROTECTED=$'other/app sha256:000000r3 prod current\n' run main.json
expect "a name outside fabrica/ is refused" 2 ""
PROTECTED=$'fabrica/pons-test sha256:000000r3\n' run main.json
expect "a short line is refused" 2 ""
PROTECTED=$'fabrica/other sha256:000000r3 prod current\n' run main.json
expect "the same digest in another repository protects nothing here" 0 "r3 r4 r5 u1 "

: > "$work/log"
set +e
out="$(PATH="$work:$PATH" FIXTURE="$fixtures/main.json" STUB_LOG="$work/log" NOW="2026-12-15T00:00:00Z" \
  bash "$script" ocid1.compartment.oc1..mockprod 2>&1)"
code=$?
set -e
[[ "$code" == 2 && ! -s "$work/log" ]] || fail "no --protected list: the run must not start (exit $code)"

# --- Site images follow the rule, by what pons's sites file names (docs/pons/hosted-sites.md P5) ---
# 8 fabrica/sites images, all 61 days old, more than the newest 5: many sites share the repository, so what
# runs is often not among the newest.
run sites.json
sites_unnamed="$deleted"
[[ "$(grep -o 's[0-9]' <<<"$sites_unnamed" | wc -l)" -ge 2 ]] || fail "sites: too few old images go, got '$sites_unnamed'"
first="$(grep -o 's[0-9]' <<<"$sites_unnamed" | head -1)"
PROTECTED="fabrica/sites sha256:000000$first prod current"$'\n' run sites.json
expect "a site image pons names is kept, however old" 0 "${sites_unnamed/$first /}"
grep -q "fabrica/sites.*000000$first.*keep.*named by pons (prod current)" <<<"$out" || fail "sites: the reason must name pons"

# --- Guards ---------------------------------------------------------------------------------------
run many.json
expect "more than MAX_DELETIONS stops without deleting" 1 ""

KEEP_NEWEST=0 run main.json
expect "KEEP_NEWEST below 5 refused" 2 ""
MIN_AGE_DAYS=-1 run main.json
expect "negative MIN_AGE_DAYS refused" 2 ""

STUB_FAIL="image get" run main.json
expect "an API error stops without deleting" 2 ""
unset STUB_FAIL

# --- The workflow keeps the rule (FR-014) ---------------------------------------------------------
wf="$(tr -d '\r' < "$workflow")"
grep -qE '^    - cron: "[^"]+"' <<<"$wf" || fail "workflow: the schedule is gone"
n="$(sed -n 's/^ *KEEP_NEWEST: *"\{0,1\}\([0-9]*\)"\{0,1\}$/\1/p' <<<"$wf")"
[[ -n "$n" && "$n" -ge 5 ]] || fail "workflow: KEEP_NEWEST must be at least 5 (got '$n')"
d="$(sed -n "s/^ *MIN_AGE_DAYS: \${{ inputs.min_age_days || '\([0-9]*\)' }}$/\1/p" <<<"$wf")"
[[ -n "$d" && "$d" -ge 30 ]] || fail "workflow: the scheduled MIN_AGE_DAYS must be at least 30 (got '$d')"
grep -q 'scripts/pons-protected.py' <<<"$wf" || fail "workflow: pons's version files are not read"
grep -q 'repository: Okoyenta/pons' <<<"$wf" || fail "workflow: pons's repository is not checked out"
grep -qF "PONS_READ: \${{ steps.pons.outcome == 'success' }}" <<<"$wf" &&
  grep -qF 'if [[ "$PONS_READ" != true ]]; then' <<<"$wf" &&
  grep -A2 -F 'if [[ "$PONS_READ" != true ]]; then' <<<"$wf" | grep -qF 'args+=(--dry-run)' ||
  fail "workflow: a run that could not read pons's files must not delete"
for label in prod prod-previous staging staging-previous; do
  grep -qE "^readonly DEPLOY_LABELS=.*\"$label\"" "$script" || fail "script: deploy label $label is not kept"
done

echo "registry-cleanup: $pass passed, $failed failed"
[[ "$failed" == 0 ]]
