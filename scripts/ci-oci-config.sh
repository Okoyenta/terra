#!/usr/bin/env bash
# Write an OCI config profile "CI" from the environment's secrets, for the provider and the oci
# backend. The private key goes to $RUNNER_TEMP and is removed by the workflow's cleanup step.
#   needs: OCI_USER_OCID OCI_FINGERPRINT OCI_TENANCY_OCID OCI_REGION OCI_PRIVATE_KEY
set -euo pipefail

: "${OCI_USER_OCID:?}" "${OCI_FINGERPRINT:?}" "${OCI_TENANCY_OCID:?}" "${OCI_REGION:?}" "${OCI_PRIVATE_KEY:?}"
: "${RUNNER_TEMP:?}"

key_file="$RUNNER_TEMP/oci_api_key.pem"
umask 077
printf '%s\n' "$OCI_PRIVATE_KEY" > "$key_file"

mkdir -p "$HOME/.oci"
cat > "$HOME/.oci/config" <<CFG
[CI]
user=${OCI_USER_OCID}
fingerprint=${OCI_FINGERPRINT}
tenancy=${OCI_TENANCY_OCID}
region=${OCI_REGION}
key_file=${key_file}
CFG
chmod 600 "$HOME/.oci/config"
