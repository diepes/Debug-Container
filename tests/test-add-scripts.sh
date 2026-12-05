#!/usr/bin/env bash
# Test the add-*.sh scripts inside a built image.
# Usage: tests/test-add-scripts.sh <image> [tool ...]   (default: every src/add-tools/add-*.sh except add-all-tools.sh)
#        tests/test-add-scripts.sh --list               print discovered tool names, one per line
# A new add-<tool>.sh needs a matching entry in verify_cmd below, otherwise its test fails.
# Each tool is installed in a fresh container, verified, then installed again to check idempotency.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

discover_tools() {
    local script name
    for script in "${here}"/../src/add-tools/add-*.sh; do
        name="$(basename "$script" .sh)"
        name="${name#add-}"
        [ "$name" = "all-tools" ] && continue
        echo "$name"
    done
}

if [ "${1:-}" = "--list" ]; then
    discover_tools
    exit 0
fi

image="${1:?usage: $0 <image> [tool ...] | --list}"
shift
tools=("$@")
if [ "${#tools[@]}" -eq 0 ]; then
    # while-read instead of mapfile: macOS ships bash 3.2
    while IFS= read -r name; do tools+=("$name"); done < <(discover_tools)
fi

verify_cmd() {
    case "$1" in
        ansible-and-modules) echo 'ansible --version && ansible-galaxy collection list azure.azcollection' ;;
        azure-cli) echo 'az version' ;;
        aws-cli) echo 'aws --version' ;;
        terraform) echo 'terraform version' ;;
        node) echo '. /usr/local/nvm/nvm.sh && node --version' ;;
        rust) echo 'cargo --version' ;;
        *) echo "unknown tool: $1" >&2; return 1 ;;
    esac
}

# Run one tool test, output goes to stdout (buffered per tool by the caller)
run_tool() {
    local tool="$1" verify
    verify="$(verify_cmd "$tool")" || return 1
    # Run install twice: the second run must succeed quickly (idempotent)
    docker run --rm "$image" bash -c "add-${tool}.sh && add-${tool}.sh && ${verify}"
}

# Tools run in parallel (each in its own container), JOBS=<n> limits concurrency (default: all)
JOBS="${JOBS:-0}"
outdir="$(mktemp -d)"
trap 'rm -rf "$outdir"' EXIT

pids=()
i=0
for tool in "${tools[@]}"; do
    if [ "$JOBS" -gt 0 ] && [ "$i" -ge "$JOBS" ]; then
        wait "${pids[$((i - JOBS))]}" || true
    fi
    ( run_tool "$tool" > "${outdir}/${tool}.log" 2>&1 ) &
    pids+=("$!")
    i=$((i + 1))
done

# Collect in order, print each tool's log as one block so output is not interleaved
failed=()
i=0
for tool in "${tools[@]}"; do
    if wait "${pids[$i]}"; then status=PASS; else status=FAIL; failed+=("$tool"); fi
    # Collapsible group per tool in the GitHub Actions log
    if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::group::${status} add-${tool}.sh"; else echo "=== add-${tool}.sh"; fi
    cat "${outdir}/${tool}.log"
    [ -n "${GITHUB_ACTIONS:-}" ] && echo "::endgroup::"
    echo "${status} ${tool}"
    i=$((i + 1))
done

if [ "${#failed[@]}" -gt 0 ]; then
    echo "Failed: ${failed[*]}" >&2
    exit 1
fi
echo "All add-*.sh tests passed"
