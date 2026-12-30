#!/usr/bin/env bash
set -euo pipefail
cd /c/legacy
tools=(curl git zip unzip mingw-w64-ucrt-x86_64-nsis)
case "$MSYSTEM" in
  MINGW32)
    # Keep GCC 15 and its i686 runtime in one transaction.
    pacman --noconfirm -S --needed "${tools[@]}"
    bash archives.sh
    ;;
  MINGW64)
    pacman --noconfirm -S --needed "${tools[@]}" mingw-w64-x86_64-{gcc,ccache,cmake,ninja,pkgconf,python,openssl}
    bash archives.sh mingw-w64-x86_64-libsrtp-2.8.0-1-any.pkg.tar.zst
    ;;
  *) exit 1 ;;
esac
pacman -Q > manifest.txt
pacman --noconfirm -Scc
