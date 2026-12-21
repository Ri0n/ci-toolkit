#!/usr/bin/env bash
# Resolve a CI version from commit metadata without deepening the source checkout.
# Adapted from MatterLeast PR #671.
set -euo pipefail
source_sha=${PR_HEAD_SHA:-$(git -c safe.directory="$PWD" rev-parse HEAD)}
mainline=${CI_MAINLINE_SHA:-${CI_MAINLINE_REF:-refs/heads/master}}
url=${CI_REPOSITORY_URL:-$(git -c safe.directory="$PWD" remote get-url origin)}
history=$(mktemp -d)
trap 'rm -rf "$history"' EXIT
git init -q --bare "$history"
cd "$history"
# This repository lasts only for version resolution. Automatic maintenance
# may detach after fetch and recreate commit-graph/pack files while the EXIT
# trap removes the repository. Disable it locally, including for lazy fetches.
git config maintenance.auto false
git config gc.auto 0
git remote add origin "$url"
git fetch -q --no-tags --filter=tree:0 origin \
    "$mainline:refs/heads/mainline" "$source_sha:refs/heads/source" 'refs/tags/v*:refs/tags/v*'
# Select the newest first-parent mainline commit reachable from the source,
# including when the source is a feature commit already merged into mainline.
unreachable=$(git rev-list --first-parent --count mainline --not source)
base=$(git rev-parse --verify "mainline~$unreachable")
git for-each-ref --format='%(refname:strip=2) %(objectname) %(*objectname)' refs/tags > tags.txt
git rev-list --first-parent "$base" | awk '
    FILENAME == "tags.txt" {
        if ($1 ~ /^v[0-9]+\.[0-9]+$/)
            release[($3 ? $3 : $2)] = substr($1, 2)
        next
    }
    !found && ($1 in release) {
        print release[$1] (FNR == 1 ? "" : "." (FNR - 1))
        found = 1
    }
    END {
        if (!found) {
            print "No vMAJOR.MINOR release on mainline before the branch point" > "/dev/stderr"
            exit 1
        }
    }
' tags.txt -
