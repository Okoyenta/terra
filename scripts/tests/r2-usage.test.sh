#!/usr/bin/env bash
# Table test of scripts/r2-usage.sh (spec 008 FR-016; research R4; quickstart §6). No cloud: a fake
# curl on PATH returns a canned metrics body. Each case is (body, threshold) -> exit code.
#   usage: bash scripts/tests/r2-usage.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../r2-usage.sh"

fake="$(mktemp -d)"
trap 'rm -rf "$fake"' EXIT
cat >"$fake/curl" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null # the config with the token arrives on stdin; ignore it
printf '%s' "$FAKE_BODY"
exit "${FAKE_EXIT:-0}"
EOF
chmod +x "$fake/curl"

pass=0
fail=0

case_() { # name, want-exit, threshold, body, [curl-exit]
  local name="$1" want="$2" threshold="$3" body="$4" curl_exit="${5:-0}" got
  set +e
  PATH="$fake:$PATH" FAKE_BODY="$body" FAKE_EXIT="$curl_exit" \
    CLOUDFLARE_API_TOKEN="fake-token" CLOUDFLARE_ACCOUNT_ID="0123456789abcdef0123456789abcdef" \
    bash "$script" "$threshold" >"$fake/out" 2>&1
  got=$?
  set -e
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL $name: want exit $want, got $got: $(head -c 200 "$fake/out")" >&2
  fi
  if grep -q "fake-token" "$fake/out"; then
    fail=$((fail + 1))
    echo "FAIL $name: the token was printed" >&2
  fi
}

gib=1073741824
eight=$((8 * gib))
ok() { # published payload, metadata, uploaded payload
  printf '{"success":true,"result":{"standard":{"published":{"payloadSize":%s,"metadataSize":%s,"objects":3},"uploaded":{"payloadSize":%s,"metadataSize":0,"objects":0}}}}' "$1" "$2" "$3"
}

case_ "empty account is under 8 GB"              0 "$eight" "$(ok 0 0 0)"
case_ "7.9 GB is under 8 GB"                     0 "$eight" "$(ok $((eight - gib / 10)) 0 0)"
case_ "exactly 8 GB warns"                       1 "$eight" "$(ok "$eight" 0 0)"
case_ "metadata pushes it over"                  1 "$eight" "$(ok $((eight - 10)) 20 0)"
case_ "unfinished uploads count"                 1 "$eight" "$(ok $((eight - gib)) 0 "$gib")"
case_ "a 1-byte threshold fails on any data"     1 1 "$(ok 1 0 0)"
case_ "missing uploaded block counts as 0"       0 "$eight" '{"success":true,"result":{"standard":{"published":{"payloadSize":5,"metadataSize":1}}}}'
case_ "no Standard block is an error"            2 "$eight" '{"success":true,"result":{}}'
case_ "success=false is an error"                2 "$eight" '{"success":false,"errors":[{"code":10000,"message":"Authentication error"}]}'
case_ "a failed request is an error"             2 "$eight" '{"success":false}' 22
case_ "a non-numeric threshold is refused"       2 "8GB" "$(ok 0 0 0)"
case_ "a zero threshold is refused"              2 0 "$(ok 0 0 0)"

# The warning names the runbook entry the issue and the drift step point to.
PATH="$fake:$PATH" FAKE_BODY="$(ok "$eight" 0 0)" CLOUDFLARE_API_TOKEN=x CLOUDFLARE_ACCOUNT_ID=y \
  bash "$script" "$eight" >"$fake/out" 2>&1 || true
if grep -q '^WARNING: R2 storage above 8.00 GB (runbook r2-usage)\.$' "$fake/out"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL warning line: $(cat "$fake/out")" >&2
fi

echo "r2-usage: $pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
