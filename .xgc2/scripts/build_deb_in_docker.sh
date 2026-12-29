#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

UBUNTU_VERSION="${UBUNTU_VERSION:-20.04}"
DOCKER_IMAGE="${DOCKER_IMAGE:-}"
WORK_DIR="${WORK_DIR:-${REPO_ROOT}/.work/docker-${UBUNTU_VERSION}}"
OUTPUT_DIR="${OUTPUT_DIR:-${REPO_ROOT}/debs}"
INSTALL_CHECK="${INSTALL_CHECK:-true}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ubuntu-version)
      UBUNTU_VERSION="$2"
      shift 2
      ;;
    --image)
      DOCKER_IMAGE="$2"
      shift 2
      ;;
    --work-dir)
      WORK_DIR="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --skip-install-check)
      INSTALL_CHECK=false
      shift
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

case "${UBUNTU_VERSION}" in
  20.04) PACKAGE_DISTRIBUTION="focal" ;;
  22.04) PACKAGE_DISTRIBUTION="jammy" ;;
  24.04) PACKAGE_DISTRIBUTION="noble" ;;
  *)
    echo "unsupported Ubuntu version: ${UBUNTU_VERSION}" >&2
    exit 1
    ;;
esac
case "$PACKAGE_DISTRIBUTION" in
  focal) pinned="ghcr.io/xgc-team/xgc2-images/xgc2-build-focal-dev:1.0.0@sha256:d41236a6f40b6da579558d0d28ff6065eb1b796b043b29d1baafc3f1f6ab4208" ;;
  jammy) pinned="ghcr.io/xgc-team/xgc2-images/xgc2-build-jammy-dev:1.0.0@sha256:e55e8ec7adf1429e8c7bff8c5ea3ed27e24870b8d72acf01bde76628547b74d6" ;;
  noble) pinned="ghcr.io/xgc-team/xgc2-images/xgc2-build-noble-dev:1.0.0@sha256:c6d65f38a18bf53c3c8826e3bb852775cc7e14d437ec20ec59f4064f83f49f0e" ;;
esac
if [[ -n "$DOCKER_IMAGE" && "$DOCKER_IMAGE" != "$pinned" ]]; then
  echo "Use the reviewed build image for this Ubuntu suite." >&2
  exit 2
fi
DOCKER_IMAGE="$pinned"
bash "${SCRIPT_DIR}/check_license_inputs.sh"

mkdir -p "$WORK_DIR" "$OUTPUT_DIR"
export SOURCE_DATE_EPOCH="$(git -C "$REPO_ROOT" log -1 --format=%ct)"
[[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]] || exit 2
snapshot=$(mktemp -d "$WORK_DIR/checkout.XXXXXX")
trap 'rm -rf -- "$snapshot"' EXIT
bash "$SCRIPT_DIR/export_source.sh" "$snapshot"
docker pull "$DOCKER_IMAGE"
docker run --rm --network none --user "$(id -u):$(id -g)" \
  --cap-drop ALL --security-opt no-new-privileges -e HOME=/tmp \
  -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" -e PACKAGE_DISTRIBUTION="$PACKAGE_DISTRIBUTION" \
  -v "$snapshot:/source:ro" -v "$OUTPUT_DIR:/out" \
  "$DOCKER_IMAGE" bash /source/.xgc2/scripts/build_native.sh /out

if [[ "${INSTALL_CHECK}" == "true" ]]; then
  docker run --rm --network none \
    -e DEBIAN_FRONTEND=noninteractive \
    -v "$snapshot:/workspace/mavlink-router:ro" \
    -v "${OUTPUT_DIR}:/workspace/out:ro" \
    "${DOCKER_IMAGE}" \
    bash -lc '
      set -euo pipefail
      mkdir -p /tmp/sources /tmp/lists/partial
      apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=/tmp/sources \
        -o Dir::State::lists=/tmp/lists install -y --no-remove --no-install-recommends \
        /workspace/out/xgc-mavlink-router_*.deb
      /workspace/mavlink-router/.xgc2/scripts/check_installed_package.sh --loopback
    '
fi

echo "Debian package output:"
find "${OUTPUT_DIR}" -maxdepth 1 -type f -name "*.deb" -print | sort
