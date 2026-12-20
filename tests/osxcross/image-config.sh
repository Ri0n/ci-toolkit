#!/usr/bin/env bash
# Validate configuration identity and prebuilt image validation without Docker.
set -euo pipefail
actions=$(cd "$(dirname "$0")/../../actions/setup-osxcross" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/context" "$root/bin"
printf 'FROM scratch\n' > "$root/context/Dockerfile"
configure() { bash "$actions/image-config.sh" "$root/context" "$@"; }
first=$(configure 6.12.1 'qtwebsockets qtmultimedia qtmultimedia')
[[ "$first" == "$(configure 6.12.1 'qtmultimedia qtwebsockets')" ]]
[[ "$first" != "$(configure 6.12.1 'qtmultimedia')" ]]
[[ "$first" != "$(configure 6.12.2 'qtmultimedia qtwebsockets')" ]]
grep -Fx 'modules=' <<< "$(configure 6.12.1 '')"
for ref in ghcr.io/rion/osxcross:latest '-not-an-image@sha256:abc'; do
    if configure 6.12.1 '' "$ref"; then exit 1; fi
done
digest=sha256:$(printf 'a%.0s' {1..64})
ref="ghcr.io/rion/osxcross@$digest"
pinned=$(configure 6.12.1 'qtmultimedia qtwebsockets' "$ref")
[[ "$pinned" != "$first" ]]
[[ "$(grep '^recipe=' <<< "$pinned")" == "$(grep '^recipe=' <<< "$first")" ]]
mkdir "$root/context/__pycache__"
touch "$root/context/__pycache__/deploy.cpython-312.pyc"
[[ "$first" == "$(configure 6.12.1 'qtwebsockets qtmultimedia')" ]]
recipe=$(sed -n 's/^recipe=//p' <<< "$first")
printf '# change\n' >> "$root/context/Dockerfile"
[[ "$first" != "$(configure 6.12.1 'qtwebsockets qtmultimedia')" ]]
if configure 6.12 'qtmultimedia'; then exit 1; fi
if configure 6.12.1 'qtmultimedia;false'; then exit 1; fi
cat > "$root/bin/docker" <<'EOF'
#!/usr/bin/env bash
set -eu
case "$4" in
    *Architecture*) echo "${MOCK_PLATFORM:-linux/amd64}" ;;
    *qt-version*) echo "${MOCK_QT:-6.12.1}" ;;
    *qt-modules*) echo "${MOCK_MODULES-qtmultimedia qtwebsockets}" ;;
    *recipe*) echo "$MOCK_RECIPE" ;;
    *) exit 2 ;;
esac
EOF
chmod +x "$root/bin/docker"
export PATH="$root/bin:$PATH" MOCK_RECIPE="$recipe"
verify() { bash "$actions/verify-image.sh" "$ref" 6.12.1 'qtmultimedia qtwebsockets' "$recipe"; }
verify
if MOCK_PLATFORM=linux/arm64 verify; then exit 1; fi
if MOCK_QT=6.12.2 verify; then exit 1; fi
if MOCK_MODULES=qtmultimedia verify; then exit 1; fi
if MOCK_RECIPE=invalid verify; then exit 1; fi
