#!/usr/bin/env bash
# Run the same checks as CI locally: shellcheck, build the slim image, test the add-*.sh scripts.
# Usage: tests/ci-local.sh [lint|build|test|all] [tool ...]
#   no args / all   run every stage (tools = all add-*.sh)
#   lint            shellcheck only
#   build           docker build only
#   test [tool ...] test add-*.sh scripts in the built image
# Env: IMAGE=debug:slim   image tag to build and test
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
IMAGE="${IMAGE:-debug:slim}"

lint() {
    if command -v shellcheck >/dev/null 2>&1; then
        shellcheck src/add-tools/*.sh tests/*.sh
    else
        echo "# shellcheck not installed, using docker image"
        docker run --rm -v "${PWD}:/mnt" -w /mnt koalaman/shellcheck:stable src/add-tools/*.sh tests/*.sh
    fi
}

build() {
    docker build . --file Dockerfile --tag "${IMAGE}"
}

run_tests() {
    bash tests/test-add-scripts.sh "${IMAGE}" "$@"
    docker images "${IMAGE}" --format 'table {{.Repository}}\t{{.Tag}}\t{{.Size}}'
}

stage="${1:-all}"
[ "$#" -gt 0 ] && shift
case "$stage" in
    lint) lint ;;
    build) build ;;
    test) run_tests "$@" ;;
    all)
        echo "=== shellcheck"; lint
        echo "=== docker build ${IMAGE}"; build
        echo "=== test add-*.sh scripts"; run_tests "$@"
        ;;
    *) echo "usage: $0 [lint|build|test|all] [tool ...]" >&2; exit 2 ;;
esac
