# Quickstart: checking alert mail

Results go in `docs/proofs/0012-alert-mail.md`. Never paste a password or the owner's address.

## 1. Offline

```bash
scripts/run-tests.sh        # includes modules, bootstrap, global, prod and scripts/tests
pre-commit run --all-files
```

Expected: all pass. The tests must fail when: a second sender is added; the identity gains a right or a
credential type; another identity may use SMTP; `pons-uat-dev` may read the secret; an output or a workflow
log could carry the password; the volume limit exceeds 96.

## 2. Before the global apply

Record the existing mail and send a message from an outside account to a domain address:

```bash
for q in "MX appliedintelligent.com" "TXT appliedintelligent.com" \
         "TXT cf2024-1._domainkey.appliedintelligent.com"; do
  set -- $q; nslookup -type="$1" "$2" 1.1.1.1
done
```

## 3. Applies

| # | Root | Expected counts | Then check |
|---|---|---|---|
| 1 | `bootstrap` | 0 add, 4 change, 0 destroy | the plan step's log still shows the plan and its counts through the filter |
| 2 | `global` | 6 add, 0 change, 0 destroy | the domain's DKIM is active; the three records resolve |
| 3 | `prod` | 6 add, 0 change, 0 destroy | six alarms, all OK |
| 4 | `bootstrap` | 7 add, 1 change, 0 destroy | secret `pons-alert-mail-smtp` exists |

Anything changed or destroyed in apply 2 means existing mail could be affected: stop.

## 4. Proofs

| # | Do | Expected | Spec |
|---|---|---|---|
| 1 | `scripts/alert-mail-proof.sh` | 3 accepted; both other senders and the wrong password refused | SC-001, SC-003 |
| 2 | Open the three messages, "show original" | inbox, within 5 minutes; SPF, DKIM and DMARC pass | SC-001 |
| 3 | Repeat step 2 above and the outside message | same answers; message arrives | SC-002 |
| 4 | `scripts/scope-proof.sh pons` and `pons-uat-dev` | allowed; refused | SC-004 |
| 5 | Try the secret with a production server's own identity, and with a uat or dev server's (dev started, or during the next uat run) | refused each time | SC-004 |
| 6 | Read the identity's credentials and capabilities | one SMTP credential; no console password, API key, token or S3 key | SC-003 |
| 7 | Compare the `EmailsAccepted` sum with the mail sent | equal (V6) | SC-006 |
| 8 | Cross the volume limit: send test mail up to 80 within a day, or lower the limit in a reviewed PR and restore it afterwards. One of the two is required | one warning from `prod-alerts` | SC-006 |
| 9 | Send one message to an address that does not exist on a domain we own | the undelivered alarm fires | FR-013 |
| 10 | Follow [contracts/rotation.md](contracts/rotation.md), routine | no gap; the old credential refused | SC-007 |
| 11 | After proof 10, search the logs and job summaries of every bootstrap run of this feature for `password`, above all the run that **removed** the old credential, and search the outputs | only `(redacted)`, `(sensitive value)` or `(known after apply)` | SC-005 |
| 12 | `nslookup -type=TXT _dmarc.alerts.appliedintelligent.com 1.1.1.1` | `v=DMARC1; p=reject`: forged mail is to be rejected | US1 scenario 3 |

Also `bash scripts/tests/alert-mail.test.sh`, and the next weekly drift check is clean.
