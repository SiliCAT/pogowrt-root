#!/usr/bin/env bash
# Observation only, independent of test outcome.
set -euo pipefail
export LC_ALL=C
bin=${1:?binary path required}
observe() {
    local rc
    printf '\n---'
    printf ' %q' "$@"
    printf ' ---\n'
    if "$@" 2>&1; then rc=0; else rc=$?; fi
    printf 'OBSERVATION_RC=%s\n' "$rc"
}
echo "===== R04 Artifact observation ====="
if [[ ! -f "$bin" ]]; then
    printf 'Artifact unavailable: %s (no regular file at observation time)\n' "$bin"
    exit 0
fi
observe stat -c 'MODE=%a SIZE_BYTES=%s' "$bin"
observe file "$bin"
observe readelf -h -l -d "$bin"
observe readelf --version-info "$bin"
observe ldd "$bin"
observe sha256sum "$bin"
