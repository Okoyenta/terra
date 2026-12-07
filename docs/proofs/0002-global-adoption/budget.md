# Proof: tenancy budget (spec 002 US1, FR-004, SC-005)

Applied 2026-12-07 by apply run 47839607789 (`5 added, 0 changed, 0 destroyed`). Read back the same
day with the OCI CLI (`oci budgets budget budget list`, `oci budgets budget alert-rule list`,
owner's profile, read-only).

| Field | Live | Code |
|---|---|---|
| Name | tenancy-monthly | tenancy-monthly |
| Amount | 20.0 | 20 |
| Reset | MONTHLY | MONTHLY |
| Target | COMPARTMENT: the tenancy (root) | tenancy |
| Alert rules | 4 | 4 |
| Tags | env=shared, stack=global, managed_by=terra | same |

| Rule | Type | Threshold | Recipient | Message |
|---|---|---|---|---|
| any-spend | ACTUAL | 1.0 ABSOLUTE | owner (`TF_VAR_ALERT_EMAIL`) | `[WARNING] ... see docs/runbook.md#budget-any-spend` |
| half | ACTUAL | 50 % | owner | `[WARNING] ... #budget-half` |
| exceeded | ACTUAL | 100 % | owner | `[CRITICAL] ... #budget-exceeded` |
| forecast | FORECAST | 100 % | owner | `[WARNING] ... #budget-forecast` |

Fresh plan after the apply: drift check run 47839911043, exit 0 (no changes).

First real alert email received: _date to fill in when it arrives_.
