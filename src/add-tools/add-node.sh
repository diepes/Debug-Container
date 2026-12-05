#!/usr/bin/env bash
# Install Node.js (version from NODE_VERSION, default 22) with nvm (already copied to NVM_DIR). Idempotent.
set -euo pipefail

NVM_DIR="${NVM_DIR:-/usr/local/nvm}"
NODE_VERSION="${NODE_VERSION:-22}"
export NVM_DIR

# nvm.sh is not safe with set -u
set +u
# shellcheck disable=SC1091
. "${NVM_DIR}/nvm.sh"
nvm install "${NODE_VERSION}"
set -u

# Literal $NVM_DIR must be written to .bashrc
# shellcheck disable=SC2016
bashrc_lines=(
    '[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"'
    '[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"'
)
for line in "${bashrc_lines[@]}"; do
    grep -qxF "$line" "${HOME}/.bashrc" 2>/dev/null || echo "$line" >> "${HOME}/.bashrc"
done

node --version
