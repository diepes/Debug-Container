#!/usr/bin/env bash
# Install apt packages (no recommends) and clean the apt lists. Skips if all are already installed.
# Usage: apt-install.sh <package> [package ...]
set -euo pipefail

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

if dpkg -s "$@" >/dev/null 2>&1; then
    echo "# apt packages already installed: $*"
    exit 0
fi

as_root apt-get update
as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@"
as_root rm -rf /var/lib/apt/lists/*
