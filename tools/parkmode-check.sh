#!/bin/sh
# Measure the dock/mouse lag for FixItFoundry#24 on whatever boot is running
# (park-mode test or stock), with the Logi Bolt receiver plugged into the dock.
#   sudo tools/parkmode-check.sh [seconds]
# Prints: boot entry and DT quirks, GUCTL1 park-mode bits, where the mouse and the
# Ethernet adapter sit, then mouse report rate/gaps while a download keeps the
# dock's Ethernet busy, and that download's throughput.
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
secs=${1:-30}
here=$(cd "$(dirname "$0")" && pwd)
dt=/proc/device-tree/soc@0/usb@a600000
url=${URL:-https://speed.cloudflare.com/__down?bytes=2000000000}

echo "== boot"; uname -r; cat /proc/cmdline
echo "== DT quirks on a600000:"; ls "$dt" | grep parkmode || echo "  (none: stock DTB)"
reg=/sys/kernel/debug/usb/a600000.usb/regdump
v=$(grep -m1 GUCTL1 "$reg" | grep -o '0x[0-9a-fA-F]*')
if [ -n "$v" ]; then
  printf '== GUCTL1 = %s  disable_SS(bit17)=%d  disable_HS(bit16)=%d\n' "$v" $(( (v >> 17) & 1 )) $(( (v >> 16) & 1 ))
else
  echo "== GUCTL1: not found in $reg"
fi
echo "== USB topology"; lsusb -t | sed -n '/Bus 003/,/Bus 005/p'
lsusb -t | grep -q 'Bus 00[34]' || echo "  dock not on a600000 (bus 3/4)?"
mouse=$(lsusb -d 046d:c548 | grep -o 'Bus 00[0-9]')
echo "== Logi Bolt receiver: $mouse $( [ "$mouse" = 'Bus 003' ] && echo '(on the dock, good)' || echo '(NOT on the dock: move it to the dock)')"
nic=$(for n in /sys/class/net/*; do readlink -f "$n/device" | grep -q a600000 && basename "$n"; done | head -1)
echo "== dock Ethernet: ${nic:-none found}"
[ -n "$nic" ] || exit 1

echo; echo "== download through $nic while you move the mouse in circles for $secs s ..."
out=$(mktemp)
timeout $((secs + 5)) curl -s --interface "$nic" -o /dev/null -w '%{speed_download}\n' "$url" > "$out" &
sleep 2
python3 "$here/mouse-latency.py" "$secs"
wait
bps=$(cat "$out"); rm -f "$out"
[ -n "$bps" ] && echo "Ethernet download: $(echo "$bps" | awk '{printf "%.0f Mbit/s", $1*8/1e6}')"
echo; echo "== new USB errors this boot:"; dmesg | grep -iE 'usb [34]-|xhci.*(error|halt|reset)|hub.*(reset|error)' | tail -5
