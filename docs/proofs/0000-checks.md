# Proof 0000: checks catch each planted defect

- **Task:** T018 (spec 001, SC-002; quickstart.md §1)
- **Date:** 2026-12-06
- **Base:** `a7dd781` on `001-bootstrap-change-pipeline`; `checks` passed on it (run 47653563070)
- **Method:** one throwaway branch per defect, each one commit on the base. Locally, the tool behind
  each hook was run with the hook's arguments (pre-commit itself is not installed on the laptop).
  In CI, `checks.yml` ran on push. The branches were then deleted.

| Defect | Planted change | Local result | `checks.yml` run | CI failed on |
|---|---|---|---|---|
| Bad indent | `modules/vault/main.tf`: `vault_type` mis-indented | `terraform fmt -check` exit 3, shows the diff | 47653585150 | `terraform_fmt` (diff shown) |
| Invalid reference | `modules/vault/main.tf`: `var.env` → `var.environment` | `terraform validate`: "Reference to undeclared input variable" | 47653603156 | `terraform_validate`, same message |
| Untyped variable | `modules/vault/variables.tf`: `type` removed from `compartment_id` | tflint: "`compartment_id` variable has no type (terraform_typed_variables)" | 47653612910 | `terraform_tflint`, same rule; also `terraform_docs` (README type column changes) |
| Public bucket | `modules/state-store/main.tf`: `access_type = "ObjectRead"` | trivy: "TERRA-OCI-001 (CRITICAL): Bucket access_type must be NoPublicAccess" | 47653624312 | `terraform_trivy`, TERRA-OCI-001 |
| Stale README | `modules/vault/variables.tf`: description changed, README not regenerated | terraform-docs rewrites `modules/vault/README.md` (1 line) | 47653632567 | `terraform_docs` (README diff shown) |
| Failing assertion | `bootstrap/identities.tf`: `manage policies in tenancy` added to `terraform-ci` | `terraform test`: `everyday_has_no_identity_rights_and_no_other_state` fails | 47653640784 | plan-and-mock tests, same run |

**Result:** every defect failed locally and in CI on the first try, and each failure names the problem.

## Findings while running it

- Trivy's built-in checks flag nothing for OCI (a public bucket, public IP, internet gateway and
  open ingress all scanned clean). Four repo checks were added in `.trivy/checks/`
  (TERRA-OCI-001 to 004), and `checks.yml` proves they still flag `.trivy/fixtures/public-exposure`.
- With custom checks loaded, the parallel trivy hook runs raced on trivy's check-bundle cache on a
  fresh runner. CI now downloads the bundle once before pre-commit, and the hook skips updating it.
- Rules inside nested blocks (`assign_public_ip`, `are_legacy_imds_endpoints_disabled`,
  security-list ingress) cannot be read by trivy's raw scanner; the `server` and `network` modules
  (briefs 3–4) must assert them in their tests.
