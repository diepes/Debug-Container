#!/usr/bin/env bash
# Install Azure CLI (az). Idempotent. Needs root or sudo.
set -euo pipefail

if command -v az >/dev/null 2>&1; then
    echo "# az already installed: $(az version --query '"azure-cli"' -o tsv)"
    exit 0
fi

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

curl -fsSL https://aka.ms/InstallAzureCLIDeb | as_root env DEBIAN_FRONTEND=noninteractive bash
as_root rm -rf /var/lib/apt/lists/*
az version
