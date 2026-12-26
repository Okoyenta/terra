# registry

Private repositories in Oracle Container Registry for fabrica's app images, one per entry of the app
list, named `fabrica/<app>` (spec 015). Repositories are always private and tagged; there is no input
that could make one public. Credentials are bootstrap's (`registry-publish`, `registry-fetch`), and old
images are removed by the `registry-cleanup.yml` workflow, not by this module.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 10.1.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_artifacts_container_repository.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/artifacts_container_repository) | resource |
| [oci_objectstorage_namespace.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/objectstorage_namespace) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| apps | The app list: one private repository fabrica/<key> per entry (data-model.md App list). Adding an app is one entry. | <pre>map(object({<br/>    description = string<br/>  }))</pre> | n/a | yes |
| compartment\_id | Compartment of the repositories (ai/prod). | `string` | n/a | yes |
| env | Environment of the compartment the repositories live in. Only prod has a registry (spec 015 FR-018). | `string` | n/a | yes |
| region | Region identifier, for example eu-frankfurt-1, for the registry host. | `string` | n/a | yes |
| tags | Freeform tags; must include env and stack. role = registry, app and managed\_by = terra are added by the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| host | Registry host for login, push and fetch. |
| namespace | Object storage namespace, the first part of every repository path. |
| repositories | Full repository path per app: <namespace>/fabrica/<app>. |
<!-- END_TF_DOCS -->
