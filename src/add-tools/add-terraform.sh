#!/usr/bin/env bash
# Install a Terraform binary using tfswitch (already in the image). Idempotent.
# Usage: add-terraform.sh [version]   (default: latest)
set -euo pipefail

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

if [ -n "${1:-}" ]; then
    as_root tfswitch "$1"
else
    as_root tfswitch --latest
fi
terraform version
