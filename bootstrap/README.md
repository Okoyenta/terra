# bootstrap

Creates the foundation every other stack stands on (spec `specs/001-bootstrap-change-pipeline`):

- compartments `ai`, `ai/prod`, `ai/uat`, `ai/dev` and `terraform` (sibling of `ai`);
- one virtual vault per environment (`<env>-vault`, key `<env>-secrets-key`);
- three private, versioned state stores in `terraform`: `terraform-state` (global, prod, dev),
  `terraform-state-bootstrap` (this root), `terraform-state-uat`, each with a storage alarm;
- every non-human identity, its policy and its keys (`identities.tf`), server identities
  (`server-identities.tf`) and the Cloudflare tokens (`cloudflare.tf`).

It is the **only** place that creates users, groups, policies and keys. Cost: 0 USD/month.

## Manual prerequisites (once, before the first run)

These cannot be created by code (FR-009):

1. **OCI tenancy**, upgraded to Pay As You Go, in the chosen **home region** (Always Free compute
   and MySQL exist only there; it can never change).
2. **Your own administrator access** to OCI: a profile in `~/.oci/config` (default `DEFAULT`).
3. **Cloudflare account** with the zones already added.
4. **Token-creator**: in Cloudflare, Manage Account > Account API Tokens > Create, an
   account-owned token named `terra-token-creator` with *Account API Tokens Write* plus every
   permission it delegates (the permission groups in `cloudflare.tf` and `variables.tf`). Store it
   in your password manager; it later goes into GitHub environment `identity-apply` only.
5. **GitHub settings** in [docs/github-settings.md](../docs/github-settings.md) (environments can
   be created empty and filled after the first run).
6. Tools at the pinned versions: Terraform (`.terraform-version`), OCI CLI, `openssl`.

## Keys

API keys are generated on your laptop; only the public half is ever committed. One key pair per
API-key identity (`terraform-ci`, `terraform-ci-plan`, `terraform-identity`,
`terraform-identity-plan`, `terraform-uat`, `dev-operator`, `pons`,
`pons-uat-dev`):

```bash
id=terraform-ci; ym=$(date +%Y%m)
openssl genrsa -out "$HOME/oci-keys/$id-$ym.pem" 2048
openssl rsa -pubout -in "$HOME/oci-keys/$id-$ym.pem" -out "bootstrap/keys/$id-$ym.pub.pem"
```

The file name must be `<identity>-<yyyymm>.pub.pem`, or `<identity>-<yyyymm>-<n>.pub.pem` for a second key in the same month. The private half goes straight into the
identity's GitHub environment (for the two pons identities, pons's own environments) after the apply, and is then deleted from
the laptop.

## Who reaches ai/uat (spec 005)

- `terraform-uat` runs branch code from the uat button, so it holds only what a uat run builds:
  network, instances, volumes, bastion and alarms, plus metadata reads of secrets and topics. It
  cannot read a secret's contents or touch the uat vault, key, secrets or topic (research R3).
- `terraform-ci` (global's apply) may use the uat vault and its key (needed to create secrets in
  it) and manage secrets and the alert topic there, to write the permanent uat tunnel token, the `uat-ci` Access token and
  `uat-alerts`. `terraform-ci-plan` reads their metadata only, never contents (spec 001 FR-011 as
  amended by spec 005).
- `pons-uat-dev` lists uat's servers and reads one uat secret, `pons-access-ci` (the `uat-ci` token for
  `ssh-uat`). `pons` has no right here (spec 011).

Spec 010 (dev server) adds:

- `dev-operator` may manage dev alarms (`manage alarms` in `ai:dev` except move, and `read
  metrics` in `ai:dev`; with create and delete also excluded OCI refused the suppression,
  2026-12-11), so `scripts/dev-power.sh` can set and clear the suppression on `dev-dev-down` around a
  deliberate stop. Monitoring has no per-alarm condition, so the right covers every dev alarm; a
  changed alarm shows in the weekly drift check.
- `pons-uat-dev` lists dev's servers and reads one dev secret, `pons-access-ci` (the `dev-ci` token for
  `ssh-dev`). `pons` has no right here (spec 011).

pons's two identities (spec 011): `pons` is for production only, `pons-uat-dev` for uat and dev only.
Unmerged branches run with the second, so it never holds a right in `ai:prod`.

## First run (laptop, local state)

`backend.tf` does not exist yet, so state is local for this one run.

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars   # fill in; never committed
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan -out=first.tfplan    # review: only bootstrap resources, 0 destroy
terraform -chdir=bootstrap apply first.tfplan
```

Confirm the email subscription for `bootstrap-alerts`.

## Moving the state into its own store

In the same session as the first run:

1. Add `bootstrap/backend.tf`:

   ```hcl
   terraform {
     backend "oci" {
       bucket = "terraform-state-bootstrap"
       key    = "bootstrap/terraform.tfstate"
     }
   }
   ```

2. `terraform -chdir=bootstrap init -migrate-state -backend-config="namespace=<ns>" -backend-config="region=<region>" -backend-config="config_file_profile=DEFAULT"`
3. `terraform -chdir=bootstrap plan` must say `No changes.`
4. Fill the GitHub environments (private keys, the `everyday`, `bootstrap-plan` tokens from
   `terraform output -raw …`), open the PR with `backend.tf`: its `identity-plan` run must post `No changes.`
5. Only then delete `bootstrap/terraform.tfstate*`, `first.tfplan` and the local private keys.

From now on bootstrap changes only through a PR and its posted plan, then an apply you start by
hand on `main` with that plan's counts (README "How a change happens").

## If the local state is lost before the move

Do not recreate anything by hand and do not edit state. Write `import` blocks for the existing
resources, plan until it shows imports and no creates, and apply once from the laptop; then move
the state as above.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | ~> 5.30 |
| oci | ~> 9.15 |
| time | ~> 0.14 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| alerts | ../modules/alert-topic | n/a |
| cloudflare\_token | ../modules/cloudflare-token | n/a |
| compartment\_ai | ../modules/compartment | n/a |
| compartment\_env | ../modules/compartment | n/a |
| compartment\_terraform | ../modules/compartment | n/a |
| identity | ../modules/ci-identity | n/a |
| mysql\_identity | ../modules/mysql-identity | n/a |
| server\_identity | ../modules/server-identity | n/a |
| site\_domains | ../modules/site-domains | n/a |
| state\_store | ../modules/state-store | n/a |
| storage\_service\_identity | ../modules/storage-service-identity | n/a |
| vault | ../modules/vault | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_objectstorage_namespace.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/objectstorage_namespace) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | Address that receives bootstrap's alarms (confirm the subscription from the email). | `string` | n/a | yes |
| cloudflare\_account\_id | Cloudflare account id that owns the issued tokens. | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1. Chosen once, before the first run; it cannot change. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment). | `string` | n/a | yes |
| alert\_mail\_credentials | Labels of the alert mail credentials, one or two; the last is delivered to pons. CI passes the repository variable ALERT\_MAIL\_CREDENTIALS (docs/runbook.md#alert-mail-rotate). Never reuse a label. | `list(string)` | <pre>[<br/>  "1"<br/>]</pre> | no |
| alert\_mail\_sender | The one address alert mail is sent from. Equal to alert\_mail\_sender in stacks/global/alert-mail.tf, which creates it (scripts/tests/alert-mail.test.sh compares them). | `string` | `"monitoring@alerts.appliedintelligent.com"` | no |
| cloudflare\_permission\_group\_ids | Optional map of Cloudflare permission group name to id. Leave null (normal use) to look ids up by name. | `map(string)` | `null` | no |
| domains\_file | The domains list, relative to this root (spec 017 research R1): the everyday token manages its zones (DNS, zone settings). Tests point it at a fixture; CI never sets it. | `string` | `"../stacks/domains.yaml"` | no |
| everyday\_account\_permissions | Account-level permission groups for the everyday token; extended by PR as each brief needs more. | `list(string)` | <pre>[<br/>  "Cloudflare Tunnel Write",<br/>  "Access: Apps and Policies Write",<br/>  "Access: Service Tokens Write",<br/>  "Workers R2 Storage Write",<br/>  "Pages Write",<br/>  "Notifications Write"<br/>]</pre> | no |
| everyday\_zone\_permissions | Zone-level permission groups for the everyday token, applied to every zone in the domains list. | `list(string)` | <pre>[<br/>  "DNS Write",<br/>  "Zone Settings Write",<br/>  "Zone Write"<br/>]</pre> | no |
| global\_plan\_account\_permissions | Account-level permission groups for the read-only global-plan token (spec 002 FR-020). Read groups only. The prod groups let every everyday plan refresh tunnels, Access and notifications; none reveals a tunnel credential (spec 004 R4, R13). | `list(string)` | <pre>[<br/>  "Registrar Domains Read",<br/>  "Cloudflare Tunnel Read",<br/>  "Access: Apps and Policies Read",<br/>  "Access: Service Tokens Read",<br/>  "Notifications Read",<br/>  "Workers R2 Storage Read",<br/>  "Pages Read"<br/>]</pre> | no |
| global\_plan\_zone\_permissions | Zone-level permission groups for the read-only global-plan token, applied to every zone in the account. | `list(string)` | <pre>[<br/>  "Zone Read",<br/>  "DNS Read",<br/>  "Zone Settings Read"<br/>]</pre> | no |
| oci\_profile | Profile in ~/.oci/config used to authenticate: the owner's profile on the first run, the CI profile afterwards. | `string` | `"DEFAULT"` | no |
| pons\_secret\_names | Secrets in the prod vault that pons may read. Every pons-* secret a brief adds is listed here in the same PR. | `list(string)` | <pre>[<br/>  "pons-media-prod-s3",<br/>  "pons-media-staging-s3",<br/>  "pons-r2-backup-prod",<br/>  "pons-r2-backup-staging",<br/>  "pons-access-ci",<br/>  "pons-mysql-admin",<br/>  "pons-betterstack-heartbeat",<br/>  "pons-alert-mail-smtp",<br/>  "pons-betterstack-backup-mysql-prod",<br/>  "pons-betterstack-backup-mysql-staging",<br/>  "pons-betterstack-backup-postgres-prod",<br/>  "pons-betterstack-backup-postgres-staging",<br/>  "pons-betterstack-settings-export",<br/>  "pons-betterstack-restore-drill",<br/>  "pons-registry-fetch"<br/>]</pre> | no |
| registry\_fetch\_tokens | Labels of the registry-fetch auth tokens, one or two; the last is delivered to pons. CI passes the repository variable REGISTRY\_FETCH\_TOKENS (docs/runbook.md#registry-token-rotate). Never reuse a label. | `list(string)` | <pre>[<br/>  "1"<br/>]</pre> | no |
| registry\_publish\_tokens | Labels of the registry-publish auth tokens, one or two; the last is written to the registry-publish secret. CI passes the repository variable REGISTRY\_PUBLISH\_TOKENS (docs/runbook.md#registry-token-rotate). Never reuse a label. | `list(string)` | <pre>[<br/>  "1"<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| bootstrap\_plan\_cloudflare\_token | Read-only Cloudflare token; the owner copies it into GitHub environment identity-plan. |
| compartment\_ids | Compartment OCIDs keyed ai, prod, uat, dev, terraform. |
| everyday\_cloudflare\_token | Everyday Cloudflare token; the owner copies it into GitHub environment everyday-apply. |
| global\_plan\_cloudflare\_token | Read-only Cloudflare token; the owner copies it into everyday-plan (CLOUDFLARE\_API\_TOKEN, CLOUDFLARE\_READ\_TOKEN) and everyday-apply (CLOUDFLARE\_READ\_TOKEN). |
| identity\_policies | Policy statements per identity, for review and the scope proof. |
| key\_inventory | Every key and token bootstrap manages: identity, kind, consumer, created and rotate-by dates (FR-030). |
| pages\_deploy\_token | Pages deploy token; the owner copies it into fabrica's CI secrets. |
| pons\_secret\_ids | Vault secret OCIDs (ids only, never values) that pons reads. |
| state\_buckets | State store bucket names keyed stacks, bootstrap, uat. |
| vault\_ids | Vault OCIDs keyed by environment. |
<!-- END_TF_DOCS -->
