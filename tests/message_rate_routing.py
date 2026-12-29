"""Exercise independent endpoint limits at 50 Hz using a real UDP router."""

import json
import pathlib
import select
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack

MESSAGES = {0: (50, 9), 30: (39, 28), 31: (246, 32), 32: (185, 28)}
FRAMES = 120
STEP = 0.020
WARMUP = 255


def crc(data):
    value = 0xFFFF
    for byte in data:
        x = byte ^ (value & 255)
        x ^= (x << 4) & 255
        value = ((value >> 8) ^ (x << 8) ^ (x << 3) ^ (x >> 4)) & 65535
    return value


def packet(mid, seq):
    extra, length = MESSAGES[mid]
    payload = struct.pack("<I", seq) + bytes(length - 4)
    header = bytes([length, seq, 1, 1, mid])
    return b"\xfe" + header + payload + struct.pack("<H", crc(header + payload + bytes([extra])))


def probe(router, receivers, sender, target):
    # Packet generation and checksums must not slow the offered rate on emulators.
    frames = [{mid: packet(mid, seq) for mid in MESSAGES} for seq in range(FRAMES)]
    seen = {s: {mid: set() for mid in MESSAGES} for s in receivers}
    warm = packet(0, WARMUP)
    ready = set()

    def receive_until(end, warming=False):
        while True:
            remaining = end - time.monotonic()
            if remaining <= 0:
                return
            readable, _, _ = select.select(receivers, [], [], remaining)
            for s in readable:
                data = s.recv(2048)
                if data == warm:
                    ready.add(s)
                    if warming and len(ready) == len(receivers):
                        return
                    continue
                assert len(data) >= 8 and data[0] == 254, "unexpected route payload"
                mid, seq = data[5], data[2]
                assert seq < FRAMES and data == frames[seq][mid], "corrupted route payload"
                assert seq not in seen[s][mid], (receivers[s], mid, seq, "duplicate")
                seen[s][mid].add(seq)

    timeout = time.monotonic() + 4
    while len(ready) != len(receivers):
        if router.poll() is not None or time.monotonic() >= timeout:
            raise RuntimeError("router did not deliver the readiness heartbeat to both ends")
        sender.sendto(warm, target)
        receive_until(time.monotonic() + 0.050, warming=True)

    # Use one clock for the complete run. Repeated 20 ms sleeps add every
    # syscall, descheduling delay and wake-up error to the sample duration.
    start = time.monotonic()
    for seq, frame in enumerate(frames):
        for data in frame.values():
            sender.sendto(data, target)
        receive_until(start + (seq + 1) * STEP)
    elapsed = time.monotonic() - start
    receive_until(time.monotonic() + 0.100)
    assert router.poll() is None
    report = {
        name: {str(mid): len(ids) for mid, ids in seen[s].items()}
        for s, name in receivers.items()
    }
    report["offered_seconds"] = round(elapsed, 5)
    assert elapsed <= FRAMES * STEP + 0.20, report
    for mid in MESSAGES:
        assert report["local"][str(mid)] >= 110, report
    remote = report["remote"]
    assert remote["0"] >= 110, report
    for mid, limit in (("30", 16), ("31", 29), ("32", 42)):
        assert 5 <= remote[mid] <= limit, report
    assert remote["30"] < remote["31"] < remote["32"], report
    print(json.dumps(report))


def main(binary):
    if not __debug__:
        raise RuntimeError("rate assertions require a non-optimized interpreter")
    with ExitStack() as stack:
        root = pathlib.Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="mavlink-rates-")))
        receivers = {}
        for name in ("remote", "local"):
            s = stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
            s.bind(("127.0.0.1", 0))
            s.setblocking(False)
            receivers[s] = name
        sender = stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
        sender.bind(("127.0.0.1", 0))
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as temp:
            temp.bind(("127.0.0.1", 0))
            target = temp.getsockname()
        config = f"[General]\nTcpServerPort=0\n[UdpEndpoint input]\nMode=Server\nAddress=127.0.0.1\nPort={target[1]}\n"
        for s, name in receivers.items():
            config += f"[UdpEndpoint {name}]\nMode=Normal\nAddress=127.0.0.1\nPort={s.getsockname()[1]}\n"
            if name == "remote":
                config += "MessageRatesOut=30:5,31:10,32:15\n"
        (root / "probe.conf").write_text(config)
        (root / "empty-config").mkdir()
        log = stack.enter_context((root / "probe-router.log").open("w"))
        router = subprocess.Popen(
            [binary, "-c", str(root / "probe.conf"), "-d", str(root / "empty-config")],
            stdout=log, stderr=subprocess.STDOUT,
        )
        try:
            probe(router, receivers, sender, target)
        finally:
            router.send_signal(signal.SIGTERM)
            try:
                router.wait(5)
            except subprocess.TimeoutExpired:
                router.kill()
                router.wait()
                raise


if __name__ == "__main__":
    main(sys.argv[1])
