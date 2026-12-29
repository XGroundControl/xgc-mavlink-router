#!/usr/bin/env bash
# Archive only pinned Git objects. Configuration files from a local checkout
# must never enter a build context.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
destination=${1:?expected an empty source directory}
path=modules/mavlink_c_library_v2
expected=052b8579f8aeb941f34cc9896af22cf1f38939b9
expected_tree=034980cd64b9d2e979795594ee49a7b1701fb7e8
[[ -d "$destination" && ! -L "$destination" && -z "$(find "$destination" -mindepth 1 -print -quit)" ]] || exit 2
source_sha=$(git -C "$repo" rev-parse --verify HEAD)
git -C "$repo" cat-file -e "$source_sha:.xgc2/product.yml" || {
  echo "Use the reviewed release checkout." >&2
  exit 2
}
record=$(git -C "$repo" ls-tree "$source_sha" -- "$path")
[[ "$record" == "160000 commit $expected"$'\t'"$path" ]] || {
  echo "The generated MAVLink header pin has changed." >&2
  exit 2
}
[[ "$(git -C "$repo/$path" rev-parse --verify HEAD)" == "$expected" &&
   "$(git -C "$repo/$path" rev-parse "$expected^{tree}")" == "$expected_tree" ]] || {
  echo "Initialize the exact upstream header checkout before building." >&2
  exit 2
}
git -C "$repo" archive --format=tar "$source_sha" | tar --no-same-owner -xf - -C "$destination"
mkdir -p "$destination/$path"
git -C "$repo/$path" archive --format=tar "$expected" | tar --no-same-owner -xf - -C "$destination/$path"
test -f "$destination/$path/ardupilotmega/mavlink.h"
