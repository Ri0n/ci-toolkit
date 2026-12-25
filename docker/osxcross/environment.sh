#!/usr/bin/env bash
# Source this file in a build subshell. Do not leak target tools into host builds.
osxcross_environment() {
    local arch=${1:-} target=${2:-} root=${OSXCROSS_ROOT:-/osxcross} wrapper tool_arch tool prefix
    local -a sdks tools
    case "$arch" in
        arm64) wrapper=oa64-clang; tool_arch=aarch64 ;;
        x86_64) wrapper=o64-clang; tool_arch=x86_64 ;;
        *) echo "Unsupported architecture: $arch" >&2; return 2 ;;
    esac
    [[ "$target" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || {
        echo "Invalid deployment target: $target" >&2; return 2;
    }
    local sysroot=${OSXCROSS_SYSROOT:-}
    if [[ -z "$sysroot" ]]; then
        sdks=("$root"/SDK/MacOSX*.sdk)
        if (( ${#sdks[@]} != 1 )); then
            echo "Expected exactly one macOS SDK; set OSXCROSS_SYSROOT explicitly" >&2
            return 1
        fi
        sysroot=${sdks[0]}
    fi
    [[ -d "$sysroot" ]] || { echo "Missing macOS SDK: $sysroot" >&2; return 1; }
    tools=("$root"/bin/"$tool_arch"-apple-darwin*-ar)
    if [[ "$arch" == arm64 && ! -x "${tools[0]:-}" ]]; then
        tools=("$root"/bin/arm64-apple-darwin*-ar)
    fi
    if (( ${#tools[@]} != 1 )); then
        echo "Expected exactly one tool prefix for $arch" >&2
        return 1
    fi
    prefix=${tools[0]%-ar}
    for tool in "$root/bin/$wrapper" "$root/bin/$wrapper++" "$prefix-"{ar,ranlib,install_name_tool,strip}; do
        [[ -x "$tool" ]] || { echo "Missing cross tool: $tool" >&2; return 1; }
    done
    export MACOSX_DEPLOYMENT_TARGET="$target" OSXCROSS_SYSROOT="$sysroot"
    export OSXCROSS_TOOL_PREFIX="$prefix" OSXCROSS_HOST="${prefix##*/}"
    export CC="$root/bin/$wrapper" CXX="$root/bin/$wrapper++" CC_FOR_BUILD="${CC_FOR_BUILD:-cc}"
    export AR="$prefix-ar" RANLIB="$prefix-ranlib" STRIP="$prefix-strip"
    export NM=llvm-nm INSTALL_NAME_TOOL="$prefix-install_name_tool"
}
