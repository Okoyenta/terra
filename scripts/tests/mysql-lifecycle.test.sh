#!/usr/bin/env bash
# The MySQL DB system must never be rebuilt by the provider's upgrades or a password rotation
# (spec 006 FR-007, FR-016; research R4, R7). `terraform test` cannot see `lifecycle`, and trivy's
# raw input has no nested blocks (.trivy/README.md), so this checks the source: every
# oci_mysql_mysql_db_system in modules/ and stacks/ ignores the four attributes below.
#   usage: bash scripts/tests/mysql-lifecycle.test.sh [file...]
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../.."

required=(mysql_version configuration_id admin_password availability_domain)

# Prints the body of each `resource "oci_mysql_mysql_db_system"` block, blocks separated by a NUL.
blocks() {
  awk '
    /^resource "oci_mysql_mysql_db_system"/ { inside = 1; depth = 0 }
    inside {
      print
      depth += gsub(/\{/, "{") - gsub(/\}/, "}")
      if (depth == 0 && /\}/) { inside = 0; printf "%c", 0 }
    }
  ' "$1"
}

check_file() {
  local file="$1" found=0 block ignore name
  while IFS= read -r -d '' block; do
    found=1
    ignore="$(printf '%s\n' "$block" | grep -E '^[[:space:]]*ignore_changes[[:space:]]*=' || true)"
    if [[ -z "$ignore" ]]; then
      echo "FAIL $file: oci_mysql_mysql_db_system has no lifecycle ignore_changes" >&2
      return 1
    fi
    for name in "${required[@]}"; do
      if ! grep -Eq "[[,[:space:]]${name}[],[:space:]]" <<<"$ignore"; then
        echo "FAIL $file: ignore_changes is missing ${name}" >&2
        return 1
      fi
    done
  done < <(blocks "$file")
  return $((found == 0 ? 2 : 0))
}

# --- self-test: a protected block passes, an incomplete one fails ------------------------------
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cat >"$work/good.tf" <<'EOF'
resource "oci_mysql_mysql_db_system" "this" {
  shape_name = "MySQL.Free"
  lifecycle {
    ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain]
  }
}
EOF

cat >"$work/bad.tf" <<'EOF'
resource "oci_mysql_mysql_db_system" "this" {
  shape_name = "MySQL.Free"
  lifecycle {
    ignore_changes = [mysql_version, configuration_id]
  }
}
EOF

cat >"$work/none.tf" <<'EOF'
resource "oci_mysql_mysql_db_system" "this" {
  shape_name = "MySQL.Free"
}
EOF

check_file "$work/good.tf" || { echo "self-test: a protected block was rejected" >&2; exit 1; }
if check_file "$work/bad.tf" 2>/dev/null; then echo "self-test: a missing name was accepted" >&2; exit 1; fi
if check_file "$work/none.tf" 2>/dev/null; then echo "self-test: a block without lifecycle was accepted" >&2; exit 1; fi

# --- the repository ----------------------------------------------------------------------------
if [[ $# -gt 0 ]]; then
  files=("$@")
else
  mapfile -t files < <(grep -rl --include='*.tf' '^resource "oci_mysql_mysql_db_system"' "$root/modules" "$root/stacks" 2>/dev/null || true)
fi

if [[ ${#files[@]} -eq 0 ]]; then
  echo "FAIL: no oci_mysql_mysql_db_system found; the main database must exist in code (spec 006)" >&2
  exit 1
fi

for f in "${files[@]}"; do
  check_file "$f"
  echo "ok $f: ignore_changes has ${required[*]}"
done
