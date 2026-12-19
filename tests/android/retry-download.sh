#!/usr/bin/env bash
# Retry transient repository/transport failures without hiding real build errors.
set -euo pipefail
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for attempt in 1 2 3; do
    if "$@" 2>&1 | tee "$log"; then
        exit 0
    fi
    if (( attempt == 3 )) || ! grep -Eiq 'Received status code (429|50[0234])|HTTP[^[:digit:]]*(429|50[0234])|connection (reset|timed out)|read timed out|connect timed out' "$log"; then
        exit 1
    fi
    echo "Transient download failure (attempt $attempt/3); retrying" >&2
    sleep "$((attempt * 30))"
done
