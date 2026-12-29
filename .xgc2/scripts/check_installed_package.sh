#!/usr/bin/env bash
set -euo pipefail

dpkg -s xgc-mavlink-router >/dev/null
test "$(dpkg-query -W -f='${Maintainer}' xgc-mavlink-router)" = "XGroundControl Maintainers <apt@xgroundcontrol.com>"
command -v mavlink-routerd >/dev/null
mavlink-routerd --version
test -f /lib/systemd/system/mavlink-router.service || test -f /usr/lib/systemd/system/mavlink-router.service

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
doc_dir=/usr/share/doc/xgc-mavlink-router
bash "$script_dir/check_license_inputs.sh"
cmp <(bash "$script_dir/render_copyright.sh") "$doc_dir/copyright"
for path in LICENSE NOTICE LICENSES/MAVLink-COPYING; do
  installed="$doc_dir/${path##*/}"
  if [[ -e "$installed" || -L "$installed" ]]; then
    cmp "$repo_root/$path" "$installed"
  fi
done
