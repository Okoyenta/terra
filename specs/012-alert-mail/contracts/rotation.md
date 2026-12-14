# Contract: rotating the alert mail credential

Ships as `docs/runbook.md#alert-mail-rotate`. The input is the GitHub repository variable
`ALERT_MAIL_CREDENTIALS`, a JSON list of one or two labels; unset means `["1"]`. The last label is delivered.

A run has no pull-request plan to copy counts from: start `apply` (root `bootstrap`) with four zeros, check
the plan in the job summary, then start it again with its counts.

## Routine, yearly

1. Set the variable to the current label and a new one, for example `["1","2"]`. Apply.
   Expected: 1 to add, 1 to change (the secret), 0 to destroy.
2. pons re-reads the secret. Send a test alert and wait for it to arrive. Run `scripts/alert-mail-proof.sh`.
3. Set the variable to the new label alone, `["2"]`. Apply. Expected: 0 to add, 0 to change, 1 to destroy.
4. `SECRET_STAGE=PREVIOUS scripts/alert-mail-proof.sh`: the old credential is refused.

## After a leak

1. Set the variable to a new label alone. Apply. Expected: 1 to add, 1 to change, 1 to destroy. **Alert mail
   stops here** until step 2; watch the dashboards.
2. pons re-reads the secret; send a test alert.
3. Run step 4 above. Check `EmailsAccepted` for mail we did not send.

Any other count: stop and read the plan. Never reuse a label.

**Never delete the variable once it has been set.** Unset means `["1"]`, so the next bootstrap apply would
replace the live credential. A bootstrap plan that touches the credential outside a rotation means the
variable is wrong: fix it before applying.
