#!/usr/bin/env bash
# Destroys the uat (spec 005 FR-001, FR-003, research R8), for uat.yml `destroy` and uat-reaper.yml.
# It destroys with the code that created the uat: the commit recorded in the uat state is checked out
# into a separate worktree (falling back to main, said in the summary), so a branch that changed
# providers or modules is still destroyed cleanly. Afterwards it lists ai/uat: anything left is an
# orphan and fails the run (runbook uat-orphan).
#
#   usage: scripts/uat-destroy.sh <ai/uat compartment ocid>
#   needs: an initialised stacks/uat in the current checkout (uat state), OCI profile CI,
#          OCI_NAMESPACE, OCI_REGION, RUNNER_TEMP; writes to GITHUB_STEP_SUMMARY when set.
# Never -target, -lock=false or a `terraform state` subcommand.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
compartment="${1:?ai/uat compartment OCID required}"
: "${OCI_NAMESPACE:?}" "${OCI_REGION:?}" "${RUNNER_TEMP:?}"
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"

init() {
  terraform -chdir="$1" init -input=false -no-color -reconfigure \
    -backend-config="namespace=${OCI_NAMESPACE}" \
    -backend-config="region=${OCI_REGION}" \
    -backend-config="config_file_profile=CI" >/dev/null
}

resources="$(terraform -chdir=stacks/uat show -json | jq '[.values.root_module // {} | .. | .resources? // empty | .[] | select(.mode == "managed")] | length')"
if ((resources == 0)); then
  echo "Nothing to destroy: the uat state is empty." | tee -a "$summary"
else
  commit="$(terraform -chdir=stacks/uat output -raw commit 2>/dev/null || true)"
  branch="$(terraform -chdir=stacks/uat output -raw branch 2>/dev/null || true)"
  src="$RUNNER_TEMP/uat-src"
  rm -rf "$src"
  if [[ "$commit" =~ ^[0-9a-f]{40}$ ]] && git fetch --quiet --depth=1 origin "$commit" 2>/dev/null; then
    git worktree add --quiet --detach "$src" "$commit"
    echo "Destroying the uat from ${branch:-?} at ${commit:0:7}, the code that created it." | tee -a "$summary"
  else
    git fetch --quiet --depth=1 origin main
    git worktree add --quiet --detach "$src" FETCH_HEAD
    echo "::warning::Commit '${commit:-none}' cannot be fetched; destroying with main's code."
    echo "Commit '${commit:-none}' cannot be fetched; destroying with main's code (research R8)." >>"$summary"
  fi

  init "$src/stacks/uat"
  terraform -chdir="$src/stacks/uat" plan -destroy -input=false -no-color -lock-timeout=5m -out=tfplan
  terraform -chdir="$src/stacks/uat" apply -input=false -no-color -lock-timeout=5m tfplan
  rm -f "$src/stacks/uat/tfplan"
  git worktree remove --force "$src"
  echo "Destroyed ${resources} managed resources." | tee -a "$summary"
fi

left="$(bash "$here/uat-age.sh" list "$compartment")"
if [[ -n "$left" ]]; then
  echo "::error::ai/uat still holds a VCN or instance after the destroy (runbook uat-orphan):"
  echo "$left"
  { echo "**Orphans left in ai/uat** (runbook uat-orphan):"; echo '```'; echo "$left"; echo '```'; } >>"$summary"
  exit 1
fi
echo "ai/uat holds no VCN or instance." | tee -a "$summary"
