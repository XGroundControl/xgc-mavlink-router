#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
copying="$repo_root/LICENSES/MAVLink-COPYING"
pin="$copying.sha256"
if [[ ! -s "$copying" || -L "$copying" || ! -f "$pin" || -L "$pin" ]] ||
   ! grep -Fiq 'Permission is hereby granted, free of charge' "$copying" ||
   ! grep -Fiq 'The above copyright notice and this permission notice' "$copying"; then
  echo 'Missing reviewed upstream MAVLink COPYING; see LICENSES/README.md.' >&2
  exit 1
fi
expected=$(< "$pin")
actual=$(sha256sum < "$copying")
if [[ ! "$expected" =~ ^[0-9a-f]{64}$ || "$expected" != "${actual%% *}" ]]; then
  echo 'MAVLink COPYING does not match its reviewed SHA-256; see LICENSES/README.md.' >&2
  exit 1
fi
test -s "$repo_root/LICENSE"
test -s "$repo_root/NOTICE"
