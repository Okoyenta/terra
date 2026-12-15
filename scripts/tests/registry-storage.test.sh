#!/usr/bin/env bash
# Table test of scripts/registry-storage.sh (spec 015 US7, FR-019; data-model.md Storage check). No cloud:
# a fake `oci` on PATH answers with sizes from the environment and logs every message it is asked to send.
#   usage: bash scripts/tests/registry-storage.test.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/registry-storage.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat > "$work/oci" <<'STUB'
#!/usr/bin/env bash
echo "oci $*" >> "$STUB_LOG"
case "$1 $2 $3 $4" in
  "artifacts container repository list") printf '{"data":{"items":[%s]}}' "$REPOS" ;;
  "os ns get "*) echo '{"data":"mockns"}' ;;
  "os bucket get "*) printf '{"data":{"name":"x","approximate-size":%s}}' "$BUCKET" ;;
  "ons topic list "*) echo '{"data":[{"name":"prod-alerts","topic-id":"ocid1.onstopic.oc1.eu-frankfurt-1.mock"},{"name":"other","topic-id":"ocid1.onstopic.oc1.x"}]}' ;;
  "ons message publish "*) echo "PUBLISH" >> "$STUB_LOG" ;;
  *) echo "unexpected: $*" >&2; exit 3 ;;
esac
STUB
chmod +x "$work/oci"

GiB=1073741824
pass=0
failed=0
case_() { # name, want-exit, want-publish (yes/no), repos-json, bucket-bytes, warn-gib
  local name="$1" want="$2" publish="$3" got sent=no
  : > "$work/log"
  set +e
  PATH="$work:$PATH" STUB_LOG="$work/log" REPOS="$4" BUCKET="$5" bash "$script" ocid1.compartment.oc1..mockprod "$6" > "$work/out" 2>&1
  got=$?
  set -e
  grep -q PUBLISH "$work/log" && sent=yes
  if [[ "$got" == "$want" && "$sent" == "$publish" ]]; then
    pass=$((pass + 1))
  else
    echo "FAIL: $name: exit $got (want $want), published $sent (want $publish)" >&2
    cat "$work/out" >&2
    failed=$((failed + 1))
  fi
}

one_gib_repo="{\"display-name\":\"fabrica/pons-test\",\"layers-size-in-bytes\":$GiB,\"billable-size-in-gbs\":1}"
other_repo="{\"display-name\":\"other/app\",\"layers-size-in-bytes\":$((50 * GiB)),\"billable-size-in-gbs\":50}"

# registry 1 GiB + 2 buckets x 7 GiB = 15 GiB.
case_ "under" 0 no "$one_gib_repo" $((7 * GiB)) 16
# registry 1 GiB + 2 x 7.5 GiB = 16 GiB: at the threshold warns.
case_ "at" 1 yes "$one_gib_repo" $((15 * GiB / 2)) 16
case_ "above" 1 yes "$one_gib_repo" $((9 * GiB)) 16
case_ "warn_gib 0 always warns (quickstart proof 13)" 1 yes "$one_gib_repo" 0 0
case_ "repositories outside fabrica/ are not counted" 0 no "$one_gib_repo,$other_repo" $((7 * GiB)) 16
case_ "billable size counts when larger" 1 yes "{\"display-name\":\"fabrica/a\",\"layers-size-in-bytes\":1,\"billable-size-in-gbs\":3}" $((13 * GiB / 2)) 16
case_ "a repository without a size fails, never passes" 2 no "{\"display-name\":\"fabrica/a\"}" 0 16
case_ "a bucket without a size fails" 2 no "$one_gib_repo" null 16
case_ "bad threshold" 2 no "$one_gib_repo" 0 lots

echo "registry-storage: $pass passed, $failed failed"
[[ "$failed" == 0 ]]
