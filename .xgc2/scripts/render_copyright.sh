#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cat "$repo_root/NOTICE"
# Slim images can keep copyright while filtering its companion files.
printf '\nApache License, Version 2.0 (verbatim):\n\n'
cat "$repo_root/LICENSE"
printf '\nMAVLink COPYING (verbatim generated-code portion):\n\n'
cat "$repo_root/LICENSES/MAVLink-COPYING"
