#!/usr/bin/env bash
# Table test of scripts/address-baseline.sh (spec 017 SC-002, research R9). No network: a fake `curl` on
# PATH answers per host.
#   usage: bash scripts/tests/address-baseline.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat > "$work/curl" <<'STUB'
#!/usr/bin/env bash
case "${*: -1}" in
  https://login.example.com/) printf '302 https://team.cloudflareaccess.com/cdn-cgi/access/login/x?kid=1&meta=secret' ;;
  https://open.example.com/) printf '200 ' ;;
  https://gone.example.com/) printf '000 '; exit 6 ;;
  *) printf '599 ' ;;
esac
STUB
chmod +x "$work/curl"

fail=0
want="$(printf '%s\n' "gone.example.com 000 -" "login.example.com 302 team.cloudflareaccess.com" "open.example.com 200 -")"
got="$(printf 'open.example.com\r\n\n# a comment\nlogin.example.com\ngone.example.com\nopen.example.com\n' | PATH="$work:$PATH" bash "$root/scripts/address-baseline.sh")"
if [[ "$got" != "$want" ]]; then
  echo "FAIL output:" >&2
  diff <(echo "$want") <(echo "$got") >&2 || true
  fail=1
fi

for bad in "" "https://example.com/x" "a b.example.com"; do
  if printf '%s\n' "$bad" | PATH="$work:$PATH" bash "$root/scripts/address-baseline.sh" >/dev/null 2>&1; then
    echo "FAIL accepted the input '$bad'" >&2
    fail=1
  fi
done

if (( fail == 0 )); then echo "address-baseline: passed"; fi
(( fail == 0 ))
