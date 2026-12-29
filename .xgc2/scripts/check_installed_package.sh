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

if [[ "${1:-}" == --loopback ]]; then
  python3 -B - <<'PY'
import os
from pathlib import Path
import signal
import socket
import subprocess
import tempfile
import time

with tempfile.TemporaryDirectory() as config:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    endpoint = '127.0.0.1:' + str(port)
    settings = Path(config) / 'standalone.conf'
    settings.write_text('[General]\nTcpServerPort=0\n')
    overrides = Path(config) / 'empty'
    overrides.mkdir()
    router = subprocess.Popen(['mavlink-routerd', '-c', str(settings), '-d', str(overrides),
                               '-t', '0', endpoint])
    try:
        # Confirm that this process owns the requested UDP endpoint.
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            if router.poll() is not None:
                raise SystemExit('Router exited before binding its UDP endpoint')
            # Binding precedes the main loop's signal-handler registration.
            status = Path('/proc/{}/status'.format(router.pid)).read_text()
            mask = next(row.split()[1] for row in status.splitlines() if row.startswith('SigCgt:'))
            if not int(mask, 16) & (1 << (signal.SIGTERM - 1)):
                time.sleep(0.02)
                continue
            match = '0100007F:{:04X}'.format(port)
            inodes = {line.split()[9] for line in Path('/proc/net/udp').read_text().splitlines()[1:]
                      if line.split()[1] == match}
            if any(os.readlink(str(fd)) in {'socket:[' + n + ']' for n in inodes}
                   for fd in Path('/proc/{}/fd'.format(router.pid)).iterdir()):
                break
            time.sleep(0.05)
        else:
            raise SystemExit('Router did not become ready for UDP and termination')
        router.terminate()
        if router.wait(timeout=8) != 0:
            raise SystemExit('Unexpected status on SIGTERM: {}'.format(router.returncode))
    finally:
        if router.poll() is None:
            router.kill()
            router.wait()
print('Router bound a loopback endpoint and exited cleanly.')
PY
fi
