#!/usr/bin/env bash
# Run the same checks as CI locally: shellcheck, build the slim image, test the add-*.sh scripts.
# Usage: tests/ci-local.sh [tool ...]   (default: all add-*.sh tools)
# Env:   IMAGE=debug:slim   image tag to build and test
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
IMAGE="${IMAGE:-debug:slim}"

echo "=== shellcheck"
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck src/add-tools/*.sh tests/*.sh
else
    echo "# shellcheck not installed, using docker image"
    docker run --rm -v "${PWD}:/mnt" -w /mnt koalaman/shellcheck:stable src/add-tools/*.sh tests/*.sh
fi

echo "=== docker build ${IMAGE}"
docker build . --file Dockerfile --tag "${IMAGE}"

echo "=== test add-*.sh scripts"
bash tests/test-add-scripts.sh "${IMAGE}" "$@"

echo "=== image size"
docker images "${IMAGE}" --format 'table {{.Repository}}\t{{.Tag}}\t{{.Size}}'
