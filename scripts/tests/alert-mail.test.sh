#!/usr/bin/env bash
# Guards for spec 012 (alert mail). Oracle's provider does not mark an SMTP credential's password as
# sensitive, so a plan that removes one prints it (research R6). This checks that the plan logs of
# plan.yml and apply.yml go through the redaction filter, and that the filter leaves no part of a
# password. It also checks that no Terraform output carries the credential, that bootstrap and global
# name the same sender, and scripts/alert-mail-proof.sh itself with `oci` and `ssh` as stubs.
# No cloud, no Terraform. Every password below is made up.
#   usage: bash scripts/tests/alert-mail.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
filter="$root/scripts/plan-comment.sh"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# --- The filter hides the whole value -------------------------------------------------------------
# LEAK marks every piece of a password that must not survive.
cat > "$work/plan.txt" <<'PLAN'
  # module.identity["alert-mail"].oci_identity_smtp_credential.this["1"] will be destroyed
  - resource "oci_identity_smtp_credential" "this" {
      - description = "alert-mail 1" -> null
      - password    = "LEAKplain$;k<9" -> null
      - password    = "LEAKa\"LEAKb" -> null
      - password    = "LEAKa\\" -> null
      - password    = "LEAKa\\\"LEAKb\\" -> null
      ~ password    = "LEAKold" -> "LEAKnew"
      ~ password    = "LEAKo\"LEAKp" -> "LEAKn\"LEAKq" # forces replacement
      ~ password    = "LEAKold" -> (known after apply)
      ~ "password"  = "LEAKa\"LEAKb" -> "LEAKnew"
      ~ key         = "LEAKa\"LEAKb" -> null
    }

Plan: 1 to add, 2 to change, 3 to destroy.
PLAN
out="$(bash "$filter" --redact-only < "$work/plan.txt")"
if grep -q LEAK <<<"$out"; then
  grep LEAK <<<"$out" >&2
  fail "the filter left part of a password"
fi
grep -qF 'description = "alert-mail 1" -> null' <<<"$out" || fail "the filter changed a harmless attribute"
grep -qF '# forces replacement' <<<"$out" || fail "the filter removed the replacement note"
grep -qxF 'Plan: 1 to add, 2 to change, 3 to destroy.' <<<"$out" || fail "the filter changed the counts line"

comment="$(bash "$filter" bootstrap < "$work/plan.txt")"
! grep -q LEAK <<<"$comment" || fail "the pull-request comment shows part of a password"
grep -qF '0 to import, 1 to add, 2 to change, 3 to destroy' <<<"$comment" || fail "the comment lost its counts"

# --- The workflows use it -------------------------------------------------------------------------
# Prints the `run` text of each step that plans, with continued lines joined.
unfiltered_plans() {
  "$(command -v python || command -v python3)" - "$1" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
steps = re.split(r"(?m)^      - ", text)
plans = 0
for step in steps:
    step = re.sub(r"\\\n\s*", " ", step)
    for line in step.splitlines():
        if line.lstrip().startswith("#") or not re.search(r"\bterraform\b.*\splan\s", line):
            continue
        plans += 1
        if not re.search(r"2>&1 \| scripts/plan-comment\.sh --redact-only\s*$", line):
            print("not filtered: " + line.strip())
        if not re.search(r"(?m)^\s*set -(o|[a-z]*o) pipefail\s*$", step):
            print("no pipefail: " + line.strip())
if plans == 0:
    print("no plan step found")
PY
}

for wf in plan apply; do
  bad="$(unfiltered_plans "$root/.github/workflows/$wf.yml")"
  [[ -z "$bad" ]] || fail "$wf.yml: $bad"
done

# Self-check: the guard must catch a raw plan and a filter without pipefail.
printf '      - name: plan\n        run: terraform plan -out=tfplan\n' > "$work/raw.yml"
printf '      - name: plan\n        run: |\n          terraform plan -out=x 2>&1 | scripts/plan-comment.sh --redact-only\n' > "$work/nopipefail.yml"
[[ "$(unfiltered_plans "$work/raw.yml")" == *"not filtered"* ]] || fail "the guard missed a raw plan"
[[ "$(unfiltered_plans "$work/nopipefail.yml")" == "no pipefail"* ]] || fail "the guard missed a missing pipefail"

# --- No output carries the credential -------------------------------------------------------------
# An output may list the credentials' descriptions and dates (the key inventory), nothing else of them.
leaky_outputs() {
  "$(command -v python || command -v python3)" - "$@" <<'PY'
import pathlib, re, sys
for base in sys.argv[1:]:
    for path in sorted(pathlib.Path(base).rglob("*.tf")):
        if ".terraform" in path.parts:
            continue
        text = path.read_text(encoding="utf-8")
        for m in re.finditer(r'(?ms)^output "([^"]+)" \{$.*?^\}$', text):
            block, where = m.group(0), f"{path.as_posix()}: output {m.group(1)}"
            if re.search(r"\.(password|username)\b", block) or "smtp_delivered" in block:
                print(where)
                continue
            loops = re.findall(r"for \w+, (\w+) in oci_identity_smtp_credential\.this\b", block)
            if len(loops) != block.count("oci_identity_smtp_credential"):
                print(where)
            for var in loops:
                if re.search(rf"(?<![-\w]){var}(?![-\w])(?! in oci_identity_smtp_credential\.this)(?!\.(description|time_created)\b)", block):
                    print(where)
PY
}

bad="$(leaky_outputs "$root/bootstrap" "$root/modules" "$root/stacks")"
[[ -z "$bad" ]] || fail "an output carries the mail credential: $bad"

# Self-check: the password, the whole credential and a whole loop item must all be caught.
mkdir "$work/leaks"
cat > "$work/leaks/outputs.tf" <<'TF'
output "one" {
  value = oci_identity_smtp_credential.this["1"].password
}
output "two" {
  value = oci_identity_smtp_credential.this
}
output "three" {
  value = [for k, smtp in oci_identity_smtp_credential.this : smtp]
}
output "fine" {
  value = [for k, smtp in oci_identity_smtp_credential.this : smtp.description]
}
TF
found="$(leaky_outputs "$work/leaks" | tr -d '\r' | sed 's/.*output //' | tr '\n' ' ')"
[[ "$found" == "one two three " ]] || fail "the output guard found: $found"

# --- One sender address in both roots -------------------------------------------------------------
in_bootstrap="$(tr -d '\r' < "$root/bootstrap/variables.tf" | sed -n '/^variable "alert_mail_sender"/,/^}/s/^  default *= "\(.*\)"$/\1/p')"
in_global="$(tr -d '\r' < "$root/stacks/global/alert-mail.tf" | sed -n 's/^  alert_mail_sender *= "\(.*\)"$/\1/p')"
[[ -n "$in_bootstrap" && "$in_bootstrap" == "$in_global" ]] ||
  fail "the sender differs: bootstrap '$in_bootstrap', global '$in_global'"

# --- The proof script -----------------------------------------------------------------------------
proof="$root/scripts/alert-mail-proof.sh"
stubs="$work/stubs"
mkdir -p "$stubs" "$work/fake"
real_python="$(command -v python || command -v python3)"

cat > "$stubs/oci" <<'STUB'
#!/usr/bin/env bash
echo "oci $*" >> "$STUB_LOG"
pw=FAKE-PW-CURRENT
[[ "$*" == *"--stage PREVIOUS"* ]] && pw=FAKE-PW-PREVIOUS
printf '{"host":"smtp.mock","port":587,"username":"FAKE-USER","password":"%s","from":"monitoring@alerts.example.com"}' "$pw" | base64 | tr -d '\n'
STUB
# Runs the remote command here, like the server's shell would.
cat > "$stubs/ssh" <<'STUB'
#!/usr/bin/env bash
echo "ssh $*" >> "$STUB_LOG"
[[ "$STUB_MODE" == nossh ]] && exit 255
eval "${*: -1}"
STUB
cat > "$stubs/python3" <<STUB
#!/usr/bin/env bash
PYTHONPATH="\$FAKE_LIB" exec "$real_python" "\$@"
STUB
chmod +x "$stubs"/*

# Stands in for Python's mail library; STUB_MODE picks how the service behaves.
cat > "$work/fake/smtplib.py" <<'PY'
import os
MODE = os.environ["STUB_MODE"]
class SMTPException(OSError): pass
class SMTPResponseException(SMTPException):
    def __init__(self, code, msg): self.smtp_code, self.smtp_error = code, msg
class SMTPSenderRefused(SMTPResponseException):
    def __init__(self, code, msg, sender): super().__init__(code, msg)
class SMTPDataError(SMTPResponseException): pass
class SMTPAuthenticationError(SMTPResponseException): pass
class SMTPRecipientsRefused(SMTPException):
    def __init__(self, recipients): self.recipients = recipients
class SMTP:
    def __init__(self, host, port, timeout=None): self.tls = False
    def __enter__(self): return self
    def __exit__(self, *a): return False
    def starttls(self, context=None): self.tls = True
    def login(self, user, password):
        assert self.tls, "login without TLS"
        if MODE == "down": raise TimeoutError("echoes " + password)
        good = ["FAKE-PW-CURRENT"] + (["FAKE-PW-PREVIOUS"] if MODE == "oldworks" else [])
        if password not in good and MODE != "anypassword":
            raise SMTPAuthenticationError(535, b"bad credential " + password.encode())
    def send_message(self, msg, from_addr=None, to_addrs=None):
        assert msg["From"] == from_addr
        if from_addr != "monitoring@alerts.example.com" and MODE != "anysender":
            raise SMTPSenderRefused(535, b"not authorized", from_addr)
        return {}
PY

run_proof() { # mode, expected exit (0 or nonzero), stage
  local mode="$1" want="$2" stage="${3:-}" out code=0
  : > "$work/log"
  out="$(PATH="$stubs:$PATH" STUB_MODE="$mode" STUB_LOG="$work/log" FAKE_LIB="$work/fake" PONS_PROFILE=pons \
    PROOF_PROD_VAULT=ocid1.vault.oc1..mock PROOF_TO=FAKE-OWNER@example.net SECRET_STAGE="$stage" \
    bash "$proof" 2>&1)" || code=$?
  if [[ "$want" == 0 && "$code" -ne 0 ]] || [[ "$want" != 0 && "$code" -eq 0 ]]; then
    echo "$out" >&2
    fail "alert-mail-proof, mode $mode: exit $code, wanted $want"
  fi
  ! grep -qE 'FAKE-(PW|USER|OWNER)' <<<"$out" || fail "alert-mail-proof, mode $mode: the output shows the credential or the owner's address"
  ! grep -qE 'FAKE-(PW|USER|OWNER)' "$work/log" || fail "alert-mail-proof, mode $mode: an argument carries the credential or the owner's address"
  proof_out="$out"
}

run_proof good 0
[[ "$(grep -c '| accepted | accepted | yes |' <<<"$proof_out")" == 3 ]] || fail "the proof must send three messages"
[[ "$(grep -c '| refused | refused' <<<"$proof_out")" == 3 ]] || fail "the proof must show two other senders and a wrong password refused"
run_proof anysender nonzero
run_proof anypassword nonzero
run_proof down nonzero
run_proof nossh nonzero
run_proof good 0 PREVIOUS
run_proof oldworks nonzero PREVIOUS
run_proof down nonzero PREVIOUS
# Here-strings and here-documents can be temporary files in bash, so none may hold the secret.
! grep -nE 'mktemp|<<<' "$proof" || fail "the proof script must not write the secret to a file"

echo "alert-mail: ok (logs, outputs, sender address and the proof script)"
