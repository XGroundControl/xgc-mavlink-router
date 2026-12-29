#!/usr/bin/env bash
# Assemble one package from a read-only export of the release and its headers.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
distro=${PACKAGE_DISTRIBUTION:?expected an Ubuntu codename}
jobs=${BUILD_JOBS:-2}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || exit 2
case "$distro" in focal|jammy|noble) ;; *) exit 2 ;; esac
# shellcheck disable=SC1091
source /etc/os-release
[[ "$VERSION_CODENAME" == "$distro" ]] || { echo "Unexpected build distribution." >&2; exit 2; }
[[ "${SOURCE_DATE_EPOCH:-}" =~ ^[0-9]+$ ]] || exit 2
for tool in cc c++ pkg-config ninja meson python3 strip dpkg-deb; do command -v "$tool" >/dev/null; done
dpkg-query -W -f='${db:Status-Abbrev}' libgtest-dev | grep -q '^ii'
bash "$repo/.xgc2/scripts/check_license_inputs.sh"
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
export MESON_TESTTHREADS="$jobs"
meson setup --wrap-mode=nodownload --buildtype=release --prefix=/usr \
  -Dsystemdsystemunitdir=/lib/systemd/system "$build/native" "$repo"
meson compile -j "$jobs" -C "$build/native"
for name in endpoints mainloop message-rate-routing; do
  meson test -C "$build/native" --list | grep -E "(^|:|/| )$name$" >/dev/null || {
    echo "Required test missing ($name)." >&2
    exit 1
  }
done
meson test -C "$build/native" --print-errorlogs --no-rebuild
DESTDIR="$build/stage" meson install -C "$build/native" --no-rebuild
"$repo/.xgc2/scripts/package_deb.sh" --install-root "$build/stage" --output-dir "$1" --distro "$distro"
