#!/usr/bin/env bash
# Install the Rust toolchain (minimal profile) for the current user via rustup. Idempotent.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="${HOME}/.cargo/bin:${PATH}"

if command -v cargo >/dev/null 2>&1; then
    echo "# rust already installed: $(cargo --version)"
    exit 0
fi

# Linker and dev libs commonly needed to build crates
"${here}/apt-install.sh" build-essential pkg-config libssl-dev libpq-dev musl-dev musl-tools linux-libc-dev

curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
cargo --version
