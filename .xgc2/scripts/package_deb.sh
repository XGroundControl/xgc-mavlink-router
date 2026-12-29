#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

INSTALL_ROOT=""
OUTPUT_DIR=""
DISTRO="${PACKAGE_DISTRO:-}"

product_version() {
  awk -F': *' '/^version:[[:space:]]*/ {print $2; exit}' "${REPO_ROOT}/.xgc2/product.yml"
}

VERSION="${PACKAGE_VERSION:-$(product_version)}"
if [[ -z "${VERSION}" ]]; then
  echo "package version is missing; set PACKAGE_VERSION or .xgc2/product.yml version" >&2
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-root)
      INSTALL_ROOT="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --distro)
      DISTRO="$2"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${INSTALL_ROOT}" || -z "${OUTPUT_DIR}" ]]; then
  echo "--install-root and --output-dir are required" >&2
  exit 1
fi

case "$DISTRO" in focal|jammy|noble) ;; *) echo "Expected a supported Ubuntu suite." >&2; exit 2 ;; esac
base_version="$(product_version)"
[[ "$base_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-[1-9][0-9]*$ ]] || exit 2
[[ "$VERSION" == "$base_version" || "$VERSION" == "$base_version+$DISTRO" ]] || {
  echo "Requested package version differs from the release descriptor." >&2
  exit 2
}
VERSION="$base_version+$DISTRO"

bash "${SCRIPT_DIR}/check_license_inputs.sh"

ARCH="$(dpkg --print-architecture)"
PACKAGE="xgc-mavlink-router"
BUILD_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${BUILD_DIR}"
}
trap cleanup EXIT

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}/${PACKAGE}_"*.deb

pkg_root="${BUILD_DIR}/${PACKAGE}"
mkdir -p "${pkg_root}/DEBIAN" "${pkg_root}/usr/share/doc/${PACKAGE}"

for path in \
  /usr/bin/mavlink-routerd \
  /lib/systemd/system/mavlink-router.service \
  /usr/lib/systemd/system/mavlink-router.service; do
  if [[ -e "${INSTALL_ROOT}${path}" ]]; then
    mkdir -p "${pkg_root}$(dirname "${path}")"
    cp -a "${INSTALL_ROOT}${path}" "${pkg_root}${path}"
  fi
done

if [[ ! -x "${pkg_root}/usr/bin/mavlink-routerd" ]]; then
  echo "missing installed /usr/bin/mavlink-routerd" >&2
  exit 1
fi

if [[ ! -f "${pkg_root}/lib/systemd/system/mavlink-router.service" &&
      ! -f "${pkg_root}/usr/lib/systemd/system/mavlink-router.service" ]]; then
  echo "missing installed mavlink-router.service" >&2
  exit 1
fi

find "${pkg_root}" -type d -exec chmod 0755 {} +
find "${pkg_root}" -type f -exec chmod 0644 {} +
chmod 0755 "${pkg_root}/usr/bin/mavlink-routerd"
strip --strip-unneeded "${pkg_root}/usr/bin/mavlink-routerd"

cat > "${pkg_root}/DEBIAN/control" <<EOF
Package: ${PACKAGE}
Version: ${VERSION}
Section: net
Priority: optional
Architecture: ${ARCH}
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>
Depends: libc6, libgcc-s1, libstdc++6
Suggests: systemd
Provides: mavlink-router
Conflicts: mavlink-router, xgc2-mavlink-router
Replaces: xgc2-mavlink-router
Description: XGC MAVLink router daemon
 Native Debian package for the XGC fork of mavlink-router.
 It installs mavlink-routerd into /usr/bin and a systemd service unit.
EOF

doc_dir="${pkg_root}/usr/share/doc/${PACKAGE}"
install -m 0644 "${REPO_ROOT}/LICENSE" "${REPO_ROOT}/NOTICE" \
  "${REPO_ROOT}/LICENSES/MAVLink-COPYING" "${doc_dir}/"
bash "${SCRIPT_DIR}/render_copyright.sh" > "${doc_dir}/copyright"

cat > "${doc_dir}/README" <<'EOF'
XGC MAVLink Router

Installed command:
  mavlink-routerd

Systemd unit:
  mavlink-router.service
EOF

if [[ -n "${DISTRO}" ]]; then
  printf 'Built for Ubuntu distribution: %s\n' "${DISTRO}" > "${pkg_root}/usr/share/doc/${PACKAGE}/distribution"
fi

find "${pkg_root}/DEBIAN" "${pkg_root}/usr/share/doc/${PACKAGE}" -type f -exec chmod 0644 {} +
chmod 0755 "${pkg_root}/DEBIAN"
if [[ -n "${SOURCE_DATE_EPOCH:-}" ]]; then
  [[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]] || exit 2
  find "$pkg_root" -exec touch --no-dereference --date="@$SOURCE_DATE_EPOCH" {} +
fi
dpkg-deb --root-owner-group --build "${pkg_root}" "${OUTPUT_DIR}/${PACKAGE}_${VERSION}_${ARCH}.deb" >/dev/null
find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "${PACKAGE}_*.deb" -print | sort
