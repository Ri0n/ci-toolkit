#!/usr/bin/env bash
set -euo pipefail
retry=$(cd "$(dirname "$0")" && pwd)/retry-download.sh
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export RETRY_TEST_COUNT="$root/count"
mkdir -p "$root/bin"
printf '#!/bin/sh\nexit 0\n' > "$root/bin/sleep"
chmod +x "$root/bin/sleep"
export PATH="$root/bin:$PATH"
cat > "$root/fake-build" <<'COMMAND'
#!/usr/bin/env bash
count=0
if [[ -f "$RETRY_TEST_COUNT" ]]; then read -r count < "$RETRY_TEST_COUNT"; fi
count=$((count + 1))
echo "$count" > "$RETRY_TEST_COUNT"
case "$1" in
    transient)
        if (( count < 3 )); then
            echo 'Received status code 429 from server: Too Many Requests' >&2
            exit 14
        fi ;;
    permanent)
        echo 'C++ compiler error' >&2
        exit 1 ;;
    exhausted)
        echo 'Received status code 503 from server' >&2
        exit 1 ;;
esac
COMMAND
chmod +x "$root/fake-build"
bash "$retry" "$root/fake-build" transient
[[ $(cat "$RETRY_TEST_COUNT") == 3 ]]
rm "$RETRY_TEST_COUNT"
if bash "$retry" "$root/fake-build" permanent; then exit 1; fi
[[ $(cat "$RETRY_TEST_COUNT") == 1 ]]
rm "$RETRY_TEST_COUNT"
if bash "$retry" "$root/fake-build" exhausted; then exit 1; fi
[[ $(cat "$RETRY_TEST_COUNT") == 3 ]]
