# registry module invariants on a plan with mocked providers (spec 015 FR-001 to FR-006, US4, US6;
# data-model.md App list, Repository).

mock_provider "oci" {
  override_during = plan

  mock_data "oci_objectstorage_namespace" {
    defaults = { namespace = "mockns" }
  }
}

variables {
  env            = "prod"
  compartment_id = "ocid1.compartment.oc1..mockprod"
  region         = "eu-frankfurt-1"
  apps = {
    pons-test = { description = "pons's test image" }
  }
  tags = { env = "prod", stack = "prod" }
}

# --- US4: one private repository per app ---

run "one_private_repository" {
  command = plan

  assert {
    condition = (
      length(oci_artifacts_container_repository.this) == 1 &&
      oci_artifacts_container_repository.this["pons-test"].display_name == "fabrica/pons-test" &&
      oci_artifacts_container_repository.this["pons-test"].compartment_id == "ocid1.compartment.oc1..mockprod"
    )
    error_message = "One repository named fabrica/<app> in the given compartment (data-model.md Repository.display_name)."
  }

  assert {
    condition     = oci_artifacts_container_repository.this["pons-test"].is_public == false
    error_message = "Repositories are private (spec 015 FR-004; data-model.md Repository.is_public)."
  }

  assert {
    condition     = oci_artifacts_container_repository.this["pons-test"].is_immutable == false
    error_message = "Oracle does not support immutable repositories yet (data-model.md Repository.is_immutable)."
  }

  assert {
    condition = oci_artifacts_container_repository.this["pons-test"].freeform_tags == tomap({
      env = "prod", stack = "prod", role = "registry", app = "pons-test", managed_by = "terra"
    })
    error_message = "Tags as in data-model.md Repository.freeform_tags."
  }

  assert {
    condition = (
      oci_artifacts_container_repository.this["pons-test"].readme[0].format == "TEXT_MARKDOWN" &&
      strcontains(oci_artifacts_container_repository.this["pons-test"].readme[0].content, "pons's test image") &&
      strcontains(oci_artifacts_container_repository.this["pons-test"].readme[0].content, "fingerprint")
    )
    error_message = "The readme names the app and the fingerprint rule (data-model.md Repository.readme)."
  }

  assert {
    condition = (
      output.host == "ocir.eu-frankfurt-1.oci.oraclecloud.com" &&
      output.namespace == "mockns" &&
      output.repositories == { pons-test = "mockns/fabrica/pons-test" }
    )
    error_message = "Outputs give the host, namespace and full repository paths, nothing else."
  }
}

# --- US6: adding an app adds one repository, alike in every way but its name ---

run "two_apps" {
  command = plan

  variables {
    apps = {
      pons-test = { description = "pons's test image" }
      website   = { description = "The public site" }
    }
  }

  assert {
    condition = (
      length(oci_artifacts_container_repository.this) == 2 &&
      oci_artifacts_container_repository.this["website"].display_name == "fabrica/website" &&
      oci_artifacts_container_repository.this["website"].is_public == false &&
      oci_artifacts_container_repository.this["website"].freeform_tags.app == "website"
    )
    error_message = "A second entry adds exactly one more private repository (spec 015 US6)."
  }
}

# --- Validation (data-model.md App list.key, App list.value) ---

run "rejects_bad_app_name" {
  command = plan

  variables {
    apps = { "Pons_Test" = { description = "bad" } }
  }

  expect_failures = [var.apps]
}

run "rejects_app_name_with_slash" {
  command = plan

  variables {
    apps = { "team/app" = { description = "nested" } }
  }

  expect_failures = [var.apps]
}

run "rejects_empty_description" {
  command = plan

  variables {
    apps = { pons-test = { description = "  " } }
  }

  expect_failures = [var.apps]
}

run "rejects_no_apps" {
  command = plan

  variables {
    apps = {}
  }

  expect_failures = [var.apps]
}
