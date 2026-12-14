#!/usr/bin/env bash
# Owner-run proof of alert mail (spec 012 US1, US3, US6; research R11; quickstart proofs 1 and 10).
# Run from the owner's laptop; paste the table into docs/proofs/0012-alert-mail.md, then open the three
# messages it sent and check their headers.
#
#   usage: PONS_PROFILE=<pons> PROOF_PROD_VAULT=<ocid> PROOF_TO=<your address> scripts/alert-mail-proof.sh
#   after a rotation has removed the old credential, show that it is refused:
#          SECRET_STAGE=PREVIOUS PONS_PROFILE=... (as above) scripts/alert-mail-proof.sh
#   needs: OCI CLI, jq, ssh, cloudflared (opens an Access login in the browser)
#   optional: PROOF_SSH (default ubuntu@ssh-app.appliedintelligent.com)
#
# The mail is sent from a production server, as Alertmanager will do. Nobody sees the password: it is
# read with pons's profile into a shell variable and goes to the server on standard input. It is never
# an argument, a file or output. The recipient is not printed either.
set -uo pipefail

: "${PONS_PROFILE:?PONS_PROFILE (the production pons OCI CLI profile) is required}"
: "${PROOF_PROD_VAULT:?PROOF_PROD_VAULT (the prod vault OCID) is required}"
: "${PROOF_TO:?PROOF_TO (the address that receives the test alerts) is required}"
stage="${SECRET_STAGE:-CURRENT}"
host="${PROOF_SSH:-ubuntu@ssh-app.appliedintelligent.com}"
case "$stage" in
  CURRENT | PREVIOUS) ;;
  *) echo "SECRET_STAGE must be CURRENT or PREVIOUS" >&2; exit 2 ;;
esac
export PROOF_TO

# Runs on the server. Prints one line per case: case|expected|actual. Only reply codes and error class
# names are printed, because a server's reply may repeat what it was sent.
program="$(cat <<'PY'
import json, smtplib, ssl, sys, time
from email.message import EmailMessage
from email.utils import formatdate, make_msgid

job = json.load(sys.stdin)
secret, to, previous = job["secret"], job["to"], job["stage"] == "PREVIOUS"
approved = secret["from"]
domain = approved.split("@")[1]

def refused(code):
    return "refused (%d)" % code if 500 <= code < 600 else "error: reply %d" % code

def attempt(password, sender=None, subject=""):
    """Log in and, with a sender, send one message. Says what the service did."""
    try:
        with smtplib.SMTP(secret["host"], secret["port"], timeout=30) as smtp:
            smtp.starttls(context=ssl.create_default_context())
            try:
                smtp.login(secret["username"], password)
            except smtplib.SMTPAuthenticationError as e:
                # A refused login says nothing about the sender.
                return refused(e.smtp_code) if sender is None else "error: login refused"
            if sender is None:
                return "accepted"
            msg = EmailMessage()
            msg["From"], msg["To"], msg["Subject"] = sender, to, subject
            msg["Date"], msg["Message-ID"] = formatdate(), make_msgid(domain=domain)
            msg.set_content("Test of production alert mail (spec 012). No action needed.")
            smtp.send_message(msg, from_addr=sender, to_addrs=[to])
            return "accepted"
    except smtplib.SMTPRecipientsRefused as e:
        return refused(next(iter(e.recipients.values()))[0])
    except smtplib.SMTPResponseException as e:
        return refused(e.smtp_code)
    except Exception as e:
        return "error: " + type(e).__name__

def report(case, expected, actual):
    print("%s|%s|%s" % (case, expected, actual), flush=True)

if previous:
    report("log in with the previous credential", "refused", attempt(secret["password"]))
else:
    run = time.strftime("%Y-%m-%d %H:%M", time.gmtime())
    for n in (1, 2, 3):
        report("test alert %d from the approved sender" % n, "accepted",
               attempt(secret["password"], approved, "[TEST] alert mail %d of 3, %s UTC" % (n, run)))
    parent = domain.split(".", 1)[1]
    report("another address on the alerts subdomain", "refused",
           attempt(secret["password"], "other@" + domain, "[TEST] must be refused"))
    report("an address on the main domain", "refused",
           attempt(secret["password"], "monitoring@" + parent, "[TEST] must be refused"))
    report("log in with a wrong password", "refused", attempt(secret["password"] + "x"))
PY
)"

# The program holds no secret, so it may be an argument; base64 keeps it whole through both shells.
encoded="$(printf '%s' "$program" | base64 | tr -d '\r\n')"
remote="python3 -c \"import base64;exec(base64.b64decode('$encoded').decode())\""

secret="$(oci --profile "$PONS_PROFILE" secrets secret-bundle get-secret-bundle-by-name \
  --vault-id "$PROOF_PROD_VAULT" --secret-name pons-alert-mail-smtp --stage "$stage" \
  --query 'data."secret-bundle-content".content' --raw-output | tr -d '\r' | base64 -d)"
if [[ "$secret" != "{"* ]]; then
  echo "Could not read pons-alert-mail-smtp ($stage) with profile $PONS_PROFILE." >&2
  exit 2
fi

results="$(printf '%s' "$secret" | jq -c --arg stage "$stage" '{secret: ., to: env.PROOF_TO, stage: $stage}' |
  ssh -o ProxyCommand='cloudflared access ssh --hostname %h' "$host" "$remote" | tr -d '\r')"
unset secret

fail=0
count=0
echo "| Case | Expected | Actual | Pass |"
echo "|---|---|---|---|"
while IFS='|' read -r case expected actual; do
  [[ -z "$case" ]] && continue
  count=$((count + 1))
  pass=yes
  [[ "$actual" == "$expected" || "$actual" == "$expected ("* ]] || { pass="**NO**"; fail=1; }
  echo "| $case | $expected | $actual | $pass |"
done < <(printf '%s\n' "$results")

want=6
[[ "$stage" == PREVIOUS ]] && want=1
if ((count != want)); then
  echo "Only $count of $want cases ran: the server was not reached or the program stopped." >&2
  exit 1
fi
if ((fail)); then
  echo "The proof failed." >&2
  exit 1
fi
[[ "$stage" == PREVIOUS ]] || echo "Now open the three messages and check inbox, arrival time, SPF, DKIM and DMARC (quickstart proof 2)."
