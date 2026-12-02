#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
parent="$(dirname "$root")"
name="$(basename "$root")"
archive="$parent/$name.zip"

command -v zip >/dev/null || { echo "Missing required tool: zip" >&2; exit 1; }
rm -f "$archive"

(
  cd "$parent"
  zip -rq "$archive" "$name" \
    -x '*/.terraform/*' '*/__pycache__/*' '*/.pytest_cache/*' \
       '*/.DS_Store' '*/.terraform.lock.hcl' '*/deployment.json' \
       '*/.git/*' '*/dist/*'
)

echo "$archive"
