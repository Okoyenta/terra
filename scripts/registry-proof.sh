#!/usr/bin/env bash
# Owner-run proof of the image registry (spec 015 US1-US4, US8; quickstart proofs 1-9 and 11; research
# V2, V3, V8). Run from the owner's laptop after the prod apply; paste the table into
# docs/proofs/0015-app-image-registry.md.
#
#   usage: PONS_PROFILE=<pons> PROOF_PROD_VAULT=<ocid> PROOF_TENANCY=<ocid> scripts/registry-proof.sh
#   after a rotation has removed the old tokens, show that both are refused:
#          SECRET_STAGE=PREVIOUS PONS_PROFILE=... (as above) scripts/registry-proof.sh
#   needs: OCI CLI (owner profile from OCI_CLI_PROFILE, default DEFAULT), crane, jq, base64, ssh,
#          cloudflared (opens an Access login in the browser)
#   optional: PROOF_SSH (default ubuntu@ssh-app.appliedintelligent.com)
#
# Nobody sees a token. registry-publish is read with the owner's profile, pons-registry-fetch with
# pons's, each into a shell variable. crane gets a token only on standard input (`auth login
# --password-stdin`) and keeps it in a private, temporary DOCKER_CONFIG that is deleted on exit; the
# server gets the fetch token on standard input. Only cases and results are printed.
#
# The proof pushes tiny proof-* versions to fabrica/pons-test; delete them afterwards (quickstart).
set -uo pipefail

: "${PONS_PROFILE:?PONS_PROFILE (the production pons OCI CLI profile) is required}"
: "${PROOF_PROD_VAULT:?PROOF_PROD_VAULT (the prod vault OCID) is required}"
: "${PROOF_TENANCY:?PROOF_TENANCY (the tenancy OCID) is required}"
owner="${OCI_CLI_PROFILE:-DEFAULT}"
stage="${SECRET_STAGE:-CURRENT}"
host="${PROOF_SSH:-ubuntu@ssh-app.appliedintelligent.com}"
case "$stage" in
  CURRENT | PREVIOUS) ;;
  *) echo "SECRET_STAGE must be CURRENT or PREVIOUS" >&2; exit 2 ;;
esac

work="$(mktemp -d)"
chmod 700 "$work"
trap 'rm -rf "$work"; unset publish_token fetch_token' EXIT
mkdir -m 700 "$work/publish" "$work/fetch" "$work/anon" "$work/layers"

read_secret() { # profile, name -> JSON on stdout
  oci --profile "$1" secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" \
    --secret-name "$2" --stage "$stage" --query 'data."secret-bundle-content".content' --raw-output |
    tr -d '\r' | base64 -d
}

publish_json="$(read_secret "$owner" registry-publish)"
fetch_json="$(read_secret "$PONS_PROFILE" pons-registry-fetch)"
if [[ "$publish_json" != "{"* || "$fetch_json" != "{"* ]]; then
  echo "Could not read registry-publish (profile $owner) or pons-registry-fetch (profile $PONS_PROFILE), stage $stage." >&2
  exit 2
fi
field() { jq -r ".$2" <<<"$1" | tr -d '\r'; }
registry="$(field "$publish_json" registry)"
prefix="$(field "$publish_json" repository_prefix)"
repo="$registry/${prefix}pons-test"
publish_token="$(field "$publish_json" token)"
fetch_token="$(field "$fetch_json" token)"

# Each identity gets its own crane config; the token reaches crane on standard input only.
login() { # dir, username, token
  printf '%s' "$3" | DOCKER_CONFIG="$1" crane auth login "$registry" -u "$2" --password-stdin > /dev/null 2>&1
}
as() { # dir, crane args...: runs crane as that identity; prints only "ok" or "refused"
  local dir="$1"
  shift
  if DOCKER_CONFIG="$dir" crane "$@" > "$work/out" 2> "$work/err"; then echo ok; else echo refused; fi
}
layer() { # n -> a tiny, distinct layer tarball
  mkdir -p "$work/layers/$1"
  printf 'spec 015 proof %s %s\n' "$1" "$(date -u +%s)" > "$work/layers/$1/proof.txt"
  tar -C "$work/layers/$1" -cf "$work/layers/$1.tar" proof.txt
  echo "$work/layers/$1.tar"
}
digest() { DOCKER_CONFIG="$1" crane digest "$2" 2> /dev/null | tr -d '\r'; }

rows=()
fail=0
report() { # case, expected, actual, [info]
  local pass=yes
  if [[ "${4:-}" == info ]]; then
    pass="recorded"
  elif [[ "$3" != "$2" ]]; then
    pass="**NO**"
    fail=1
  fi
  rows+=("| $1 | $2 | $3 | $pass |")
}

login "$work/publish" "$(field "$publish_json" username)" "$publish_token" && publish_login=ok || publish_login=refused
login "$work/fetch" "$(field "$fetch_json" username)" "$fetch_token" && fetch_login=ok || fetch_login=refused

if [[ "$stage" == PREVIOUS ]]; then
  # A login is accepted by crane without contacting the registry, so try a real call with each.
  report "previous publishing token pushes" refused "$(as "$work/publish" append --platform linux/arm64 -f "$(layer prev)" -t "$repo:proof-previous")"
  report "previous fetching token lists" refused "$(as "$work/fetch" ls "$repo")"
else
  # 1. Publish (US1-1). V2: the secret's user name form works.
  report "1 publish proof-1 (V2 user name ${publish_login})" ok "$(as "$work/publish" append --platform linux/arm64 -f "$(layer 1)" -t "$repo:proof-1")"
  for n in 2 3 4 5 6 7 8; do
    as "$work/publish" append --platform linux/arm64 -f "$(layer "$n")" -t "$repo:proof-$n" > /dev/null
  done
  d1="$(digest "$work/publish" "$repo:proof-1")"
  d2="$(digest "$work/publish" "$repo:proof-2")"
  report "1 proof-1 listed with label and fingerprint" yes "$([[ "$d1" == sha256:* ]] && DOCKER_CONFIG="$work/publish" crane ls "$repo" 2> /dev/null | tr -d '\r' | grep -qx proof-1 && echo yes || echo no)"

  # 2. A push to an app not in the list, and Oracle's create-on-first-push setting (US1-2).
  report "2 push to fabrica/not-listed" refused "$(as "$work/publish" append --platform linux/arm64 -f "$(layer nl)" -t "$registry/${prefix}not-listed:proof")"
  created="$(oci --profile "$owner" artifacts container repository list --compartment-id "$PROOF_TENANCY" --compartment-id-in-subtree true \
    --display-name fabrica/not-listed --all --query 'length(data.items)' --raw-output 2> /dev/null | tr -d '\r')"
  report "2 repository fabrica/not-listed exists" no "$([[ "${created:-0}" == 0 ]] && echo no || echo yes)"
  first_push="$(oci --profile "$owner" artifacts container configuration get --compartment-id "$PROOF_TENANCY" \
    --query 'data."is-repository-created-on-first-push"' --raw-output 2> /dev/null | tr -d '\r')"
  report "2 create on first push" false "${first_push:-unknown}"

  # 3. Overwriting a release label (research R9: Oracle has no immutable repositories yet; recorded).
  as "$work/publish" append --platform linux/arm64 -f "$(layer x1)" -t "$repo:proof-x" > /dev/null
  report "3 overwrite release label proof-x" refused "$(as "$work/publish" append --platform linux/arm64 -f "$(layer x2)" -t "$repo:proof-x")" info

  # 4. Move a deploy label (US1-4).
  as "$work/publish" tag "$repo:proof-1" prod > /dev/null
  first="$(digest "$work/publish" "$repo:prod")"
  as "$work/publish" tag "$repo:proof-2" prod > /dev/null
  second="$(digest "$work/publish" "$repo:prod")"
  report "4 move prod from proof-1 to proof-2" yes "$([[ "$first" == "$d1" && "$second" == "$d2" && "$(digest "$work/publish" "$repo:proof-1")" == "$d1" ]] && echo yes || echo no)"
  as "$work/publish" tag "$repo:proof-1" prod > /dev/null # proof 12 starts from prod on proof-1
  as "$work/publish" tag "$repo:proof-2" prod-previous > /dev/null

  # 5, 6. The publisher deletes (V3), and pushes outside fabrica/ (US1-5).
  report "5 publisher deletes proof-x (V3)" refused "$(as "$work/publish" delete "$repo@$(digest "$work/publish" "$repo:proof-x")")"
  report "6 publisher pushes outside fabrica/" refused "$(as "$work/publish" append --platform linux/arm64 -f "$(layer out)" -t "$registry/${prefix%fabrica/}proof-outside/x:proof")"

  # 7. Fetch on prod-app by fingerprint, through pons's secret (US2-1, US2-2; V8 addresses).
  program="$(cat <<'PY'
import base64, hashlib, json, socket, sys, urllib.request
job = json.load(sys.stdin)
reg, user, tok, repo, digest = job["registry"], job["username"], job["token"], job["repo"], job["digest"]
def report(case, expected, actual):
    print("%s|%s|%s" % (case, expected, actual), flush=True)
try:
    basic = base64.b64encode(("%s:%s" % (user, tok)).encode()).decode()
    url = "https://%s/20180419/docker/token?service=%s&scope=repository:%s:pull" % (reg, reg, repo)
    req = urllib.request.Request(url, headers={"Authorization": "Basic " + basic})
    bearer = json.load(urllib.request.urlopen(req, timeout=30))["token"]
    accept = ", ".join(["application/vnd.oci.image.manifest.v1+json", "application/vnd.docker.distribution.manifest.v2+json"])
    def get(path):
        r = urllib.request.Request("https://%s/v2/%s/%s" % (reg, repo, path), headers={"Authorization": "Bearer " + bearer, "Accept": accept})
        return urllib.request.urlopen(r, timeout=60).read()
    manifest = get("manifests/" + digest)
    ok = "sha256:" + hashlib.sha256(manifest).hexdigest() == digest
    layer = json.loads(manifest)["layers"][0]["digest"]
    blob = get("blobs/" + layer)
    ok = ok and "sha256:" + hashlib.sha256(blob).hexdigest() == layer
    report("7 fetch by fingerprint on prod-app", "digests match", "digests match" if ok else "digest differs")
except Exception as e:
    report("7 fetch by fingerprint on prod-app", "digests match", "error: " + type(e).__name__)
addrs = sorted({a[4][0] for a in socket.getaddrinfo(reg, 443, proto=socket.IPPROTO_TCP)})
report("7 registry addresses (V8: compare with the service gateway range)", "recorded", " ".join(addrs))
PY
)"
  encoded="$(printf '%s' "$program" | base64 | tr -d '\r\n')"
  remote="python3 -c \"import base64;exec(base64.b64decode('$encoded').decode())\""
  remote_rows="$(jq -c --arg repo "${prefix}pons-test" --arg digest "$d1" '{registry, username, token, repo: $repo, digest: $digest}' <<<"$fetch_json" |
    ssh -o ProxyCommand='cloudflared access ssh --hostname %h' "$host" "$remote" | tr -d '\r')"
  while IFS='|' read -r c e a; do
    [[ -z "$c" ]] && continue
    if [[ "$e" == recorded ]]; then report "$c" "$e" "$a" info; else report "$c" "$e" "$a"; fi
  done < <(printf '%s\n' "$remote_rows")
  [[ -n "$remote_rows" ]] || report "7 fetch by fingerprint on prod-app" "digests match" "server not reached"

  # 8. The fetcher writes (US2-3).
  report "8 fetcher pushes" refused "$(as "$work/fetch" append --platform linux/arm64 -f "$(layer f)" -t "$repo:proof-fetch")"
  report "8 fetcher moves a label" refused "$(as "$work/fetch" tag "$repo:proof-1" proof-fetch-tag)"
  report "8 fetcher deletes" refused "$(as "$work/fetch" delete "$repo@$d2")"

  # 9. Anonymous (US4-1).
  report "9 anonymous list" refused "$(as "$work/anon" ls "$repo")"
  report "9 anonymous fetch" refused "$(as "$work/anon" digest "$repo:proof-1")"

  # 11. Credential types (US3-1).
  for id in registry-publish registry-fetch registry-cleanup; do
    caps="$(oci --profile "$owner" iam user list --compartment-id "$PROOF_TENANCY" --name "$id" --all \
      --query 'data[0].capabilities' 2> /dev/null | jq -r '[to_entries[] | select(.value == true) | .key] | sort | join(",")' | tr -d '\r')"
    want="can-use-auth-tokens"
    [[ "$id" == registry-cleanup ]] && want="can-use-api-keys"
    # DB and OAuth2 client credentials show as on for every user; the provider cannot set them (spec 012).
    report "11 $id credential types" "$want" "$(tr ',' '\n' <<<"$caps" | grep -vE 'db-credentials|o-auth2' | paste -sd, -)"
  done
fi

echo "| Case | Expected | Actual | Pass |"
echo "|---|---|---|---|"
printf '%s\n' "${rows[@]}"
if ((fail)); then
  echo "The proof failed: see the rows marked NO (a refused delete in case 5 is research V3)." >&2
  exit 1
fi
