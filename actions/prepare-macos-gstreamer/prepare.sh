#!/usr/bin/env bash
# Extract official universal SDK packages on Linux; no macOS installer execution.
set -euo pipefail
if (( $# != 6 )); then
    echo "Usage: $0 VERSION RUNTIME_SHA256 DEVEL_SHA256 FRAMEWORK_DIR DOWNLOAD_DIR {core|full}" >&2
    exit 2
fi
version=$1
runtime_sha=$2
devel_sha=$3
framework=$4
downloads=$5
profile=$6
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$runtime_sha" =~ ^[0-9a-f]{64}$ && "$devel_sha" =~ ^[0-9a-f]{64}$ ]]
[[ "$profile" == core || "$profile" == full ]]
# Do not merge into an existing SDK: that could silently retain incompatible files.
if [[ -e "$framework" || -L "$framework" ]]; then
    echo "SDK destination already exists: $framework" >&2
    exit 1
fi
command -v bsdtar >/dev/null
mkdir -p "$downloads" "$(dirname "$framework")"
downloads=$(realpath "$downloads")
framework=$(realpath -m "$framework")
[[ "$framework" != *$'\n'* && "$downloads" != *$'\n'* ]]
runtime="$downloads/gstreamer-1.0-$version-universal.pkg"
devel="$downloads/gstreamer-1.0-devel-$version-universal.pkg"
download() {
    local archive=$1 digest=$2
    if ! printf '%s  %s\n' "$digest" "$archive" | sha256sum --status -c 2>/dev/null; then
        curl --fail --location --retry 3 --output "$archive.part" \
            "https://gstreamer.freedesktop.org/data/pkg/osx/$version/$(basename "$archive")"
        printf '%s  %s\n' "$digest" "$archive.part" | sha256sum -c
        mv -f "$archive.part" "$archive"
    fi
    printf '%s  %s\n' "$digest" "$archive" | sha256sum -c
}
download "$runtime" "$runtime_sha"
download "$devel" "$devel_sha"
# A failed extraction should not leave a directory that looks like a completed SDK.
stage=$(mktemp -d "$(dirname "$framework")/.gstreamer.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
python3 "$(dirname "$0")/extract.py" "$version" "$runtime" "$devel" "$stage" --profile "$profile"
chmod 755 "$stage"
mv -T "$stage" "$framework"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'framework=%s\nprefix=%s/Versions/1.0\npkg-config-dir=%s/Versions/1.0/lib/pkgconfig\n' \
        "$framework" "$framework" "$framework" >> "$GITHUB_OUTPUT"
fi
