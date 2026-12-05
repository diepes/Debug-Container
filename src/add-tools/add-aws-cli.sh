#!/usr/bin/env bash
# Install AWS CLI v2 (aws). Idempotent. Needs root or sudo.
set -euo pipefail

if command -v aws >/dev/null 2>&1; then
    echo "# aws already installed: $(aws --version)"
    exit 0
fi

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }

case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;;
esac

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${arch}.zip" -o "${tmpdir}/awscliv2.zip"
unzip -q "${tmpdir}/awscliv2.zip" -d "$tmpdir"
as_root "${tmpdir}/aws/install"
# Bundled examples are large and not needed at runtime
as_root rm -rf /usr/local/aws-cli/v2/*/dist/awscli/examples
aws --version
