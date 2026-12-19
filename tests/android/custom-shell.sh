#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" GITHUB_WORKSPACE="$tmp/workspace" RUNNER_TEMP="$tmp/runner-temp"
export GITHUB_OUTPUT="$RUNNER_TEMP/out" ANDROID_API=28 CI_ANDROID_IMAGE=test-image CI_ANDROID_ABI=arm64-v8a
export CI_ANDROID_ENV=EXTRA_FLAG EXTRA_FLAG=enabled GH_TOKEN=do-not-forward
mkdir -p "$HOME" "$GITHUB_WORKSPACE" "$RUNNER_TEMP" "$tmp/bin"
cat > "$tmp/bin/docker" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$RUNNER_TEMP/docker-args"
SH
chmod +x "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH"
touch "$RUNNER_TEMP/script"
cd "$GITHUB_WORKSPACE"
bash "$root/actions/setup-android/ci-android" "$RUNNER_TEMP/script"
args="$RUNNER_TEMP/docker-args"
grep -Fx -- "$GITHUB_WORKSPACE:$GITHUB_WORKSPACE" "$args"
grep -Fx -- "$RUNNER_TEMP:$RUNNER_TEMP" "$args"
grep -Fx -- "$HOME/.gradle:/gradle" "$args"
grep -Fx -- "$GITHUB_WORKSPACE" "$args"
grep -Fx -- ANDROID_API "$args"
grep -Fx -- EXTRA_FLAG "$args"
grep -Fx -- GITHUB_OUTPUT "$args"
grep -Fx -- test-image "$args"
grep -Fx -- arm64-v8a "$args"
grep -Fx -- "$RUNNER_TEMP/script" "$args"
! grep -F -- GH_TOKEN "$args"
! grep -F -- do-not-forward "$args"
if CI_ANDROID_ABI=invalid bash "$root/actions/setup-android/ci-android" "$RUNNER_TEMP/script"; then
    echo "Invalid ABI accepted" >&2
    exit 1
fi
if CI_ANDROID_ENV='--privileged' bash "$root/actions/setup-android/ci-android" "$RUNNER_TEMP/script"; then
    echo "Invalid environment name accepted" >&2
    exit 1
fi
