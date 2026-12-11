#!/usr/bin/env python3
"""Measure gaps between mouse movement reports while you move the mouse in
circles. Run as root:  sudo python3 mouse-latency.py [seconds]
A wireless mouse in motion reports every 1-8 ms; gaps over 25 ms while moving
are what you feel as lag (dropped radio packets or delayed USB delivery)."""
import glob, os, struct, sys, time
secs = float(sys.argv[1]) if len(sys.argv) > 1 else 10
devs = sorted(glob.glob('/dev/input/by-id/*Logitech*event-mouse')) or sorted(glob.glob('/dev/input/by-id/*event-mouse'))
fds = [os.open(d, os.O_RDONLY | os.O_NONBLOCK) for d in devs]
FMT = 'llHHi'; SZ = struct.calcsize(FMT)
print(f'listening on {", ".join(devs)}; move the mouse in circles for {secs:.0f} s ...', flush=True)
times, end = [], time.monotonic() + secs
import select
while time.monotonic() < end:
    r, _, _ = select.select(fds, [], [], 0.1)
    for fd in r:
        try:
            data = os.read(fd, SZ * 64)
        except BlockingIOError:
            continue
        for i in range(0, len(data) - SZ + 1, SZ):
            s, us, typ, code, val = struct.unpack(FMT, data[i:i + SZ])
            if typ == 0 and code == 0:        # SYN_REPORT = one mouse report
                times.append(s + us / 1e6)
gaps = [(b - a) * 1000 for a, b in zip(times, times[1:]) if (b - a) < 0.5]   # ignore pauses > 0.5 s
if not gaps:
    sys.exit('no movement seen')
gaps.sort()
p = lambda q: gaps[min(len(gaps) - 1, int(q * len(gaps)))]
print(f'reports: {len(times)}  ({len(times) / secs:.0f}/s)')
print(f'gap median {p(0.5):.1f} ms   p95 {p(0.95):.1f} ms   p99 {p(0.99):.1f} ms   max {gaps[-1]:.1f} ms')
print(f'gaps > 25 ms: {sum(g > 25 for g in gaps)}   > 50 ms: {sum(g > 50 for g in gaps)}   > 100 ms: {sum(g > 100 for g in gaps)}')
