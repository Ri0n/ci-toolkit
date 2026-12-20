#!/usr/bin/env bash
# Test configuration identity and image-label rejection without Docker.
set -euo pipefail
actions=$(cd "$(dirname "$0")/../../actions/setup-windows-cross" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/context" "$root/bin"
printf 'FROM scratch\n' > "$root/context/Dockerfile"
sha=$(printf 'a%.0s' {1..64})
other_sha=$(printf 'b%.0s' {1..64})
configure() { bash "$actions/image-config.sh" "$root/context" "$@"; }
first=$(configure 6.12.1 "$sha" qtbase,qtsvg 'qtshadertools qtwebsockets')
[[ "$first" == "$(configure 6.12.1 "$sha" qtsvg,qtbase,qtbase 'qtwebsockets qtshadertools qtwebsockets')" ]]
[[ "$first" != "$(configure 6.12.1 "$sha" qtbase 'qtshadertools qtwebsockets')" ]]
[[ "$first" != "$(configure 6.12.1 "$other_sha" qtbase,qtsvg 'qtshadertools qtwebsockets')" ]]
[[ "$first" != "$(configure 6.12.1 "$sha" qtbase,qtsvg 'qtshadertools')" ]]
grep -Fx 'host-modules=' <<< "$(configure 6.12.1 "$sha" qtbase '')"
for ref in ghcr.io/example/sdk:latest '-not-an-image@sha256:abc'; do
    if configure 6.12.1 "$sha" qtbase '' "$ref"; then exit 1; fi
done
ref="ghcr.io/example/sdk@sha256:$sha"
pinned=$(configure 6.12.1 "$sha" qtbase,qtsvg 'qtshadertools qtwebsockets' "$ref")
[[ "$pinned" != "$first" ]]
[[ "$(grep '^recipe=' <<< "$pinned")" == "$(grep '^recipe=' <<< "$first")" ]]
recipe=$(sed -n 's/^recipe=//p' <<< "$first")
printf '# change\n' >> "$root/context/Dockerfile"
[[ "$first" != "$(configure 6.12.1 "$sha" qtbase,qtsvg 'qtshadertools qtwebsockets')" ]]
if configure 6.12 "$sha" qtbase ''; then exit 1; fi
if configure 6.12.1 abc qtbase ''; then exit 1; fi
if configure 6.12.1 "$sha" 'qtbase;false' ''; then exit 1; fi
if configure 6.12.1 "$sha" qtbase 'qtshadertools;false'; then exit 1; fi
cat > "$root/bin/docker" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$4" in
    *Architecture*) echo "${MOCK_PLATFORM:-linux/amd64}" ;;
    *qt-version*) echo "${MOCK_QT:-6.12.1}" ;;
    *qt-source-sha256*) echo "${MOCK_SHA:-$EXPECTED_SHA}" ;;
    *qt-submodules*) echo "${MOCK_TARGET:-qtbase,qtsvg}" ;;
    *qt-host-modules*) echo "${MOCK_HOST-qtshadertools qtwebsockets}" ;;
    *recipe*) echo "${MOCK_RECIPE:-$EXPECTED_RECIPE}" ;;
    *) exit 2 ;;
esac
MOCK
chmod +x "$root/bin/docker"
export PATH="$root/bin:$PATH" EXPECTED_RECIPE="$recipe" EXPECTED_SHA="$sha"
verify() { bash "$actions/verify-image.sh" "$ref" 6.12.1 "$sha" qtbase,qtsvg 'qtshadertools qtwebsockets' "$recipe"; }
verify
if MOCK_PLATFORM=linux/arm64 verify; then exit 1; fi
if MOCK_QT=6.12.2 verify; then exit 1; fi
if MOCK_SHA=invalid verify; then exit 1; fi
if MOCK_TARGET=qtbase verify; then exit 1; fi
if MOCK_HOST=qtshadertools verify; then exit 1; fi
if MOCK_RECIPE=invalid verify; then exit 1; fi
