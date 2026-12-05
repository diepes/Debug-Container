#!/usr/bin/env bash
# Install every optional tool (all add-*.sh next to this script, except this one).
# Used for the "full" image build and for manual use.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
self="$(basename "${BASH_SOURCE[0]}")"
for script in "${here}"/add-*.sh; do
    [ "$(basename "$script")" = "$self" ] && continue
    echo "# ---- $(basename "$script")"
    "$script"
done
