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
url=${URL:-https://ash-speed.hetzner.com/10GB.bin}
# RATE=30M caps the download (bytes/s; 30M is about 240 Mbit/s) so runs compare at equal load.

echo "== boot"; uname -r; cat /proc/cmdline
echo "== DT quirks on a600000:"; ls "$dt" | grep parkmode || echo "  (none: stock DTB)"
reg=/sys/kernel/debug/usb/a600000.usb/regdump
v=$(grep -m1 GUCTL1 "$reg" | grep -o '0x[0-9a-fA-F]*')
if [ -n "$v" ]; then
  printf '== GUCTL1 = %s  disable_SS(bit17)=%d  disable_HS(bit16)=%d\n' "$v" $(( (v >> 17) & 1 )) $(( (v >> 16) & 1 ))
else
  echo "== GUCTL1: not found in $reg"
fi
# Bus numbers change between boots: find the buses that belong to a600000.
buses=$(for u in /sys/bus/usb/devices/usb*; do readlink -f "$u" | grep -q a600000 && basename "$u" | tr -dc 0-9 && echo; done)
echo "== USB topology (a600000 = bus $(echo $buses | tr ' ' '/'))"
for b in $buses; do lsusb -t | awk -v b="$(printf 'Bus %03d' "$b")" 'index($0,b){p=1;print;next} /^\/:/{p=0} p'; done
mpath=$(for d in /sys/bus/usb/devices/*; do [ "$(cat "$d/idVendor" 2>/dev/null):$(cat "$d/idProduct" 2>/dev/null)" = 046d:c548 ] && readlink -f "$d"; done | head -1)
case "$mpath" in
  *a600000*) echo "== Logi Bolt receiver: on a600000 (good)";;
  "") echo "== Logi Bolt receiver: not found"; exit 1;;
  *) echo "== Logi Bolt receiver: NOT on a600000 (Type-C port0): plug the dock into the other USB-C socket"; exit 1;;
esac
nic=$(for n in /sys/class/net/*; do readlink -f "$n/device" | grep -q a600000 && basename "$n"; done | head -1)
echo "== dock Ethernet: ${nic:-none found}"
[ -n "$nic" ] || exit 1
spd=$(cat "$(readlink -f /sys/class/net/$nic/device)/../speed" 2>/dev/null)
echo "== dock Ethernet USB link: ${spd:-?}M"
[ "$spd" = 480 ] && echo "   WARNING: it fell back to USB 2 (common when the dock is plugged in at boot). The lag only shows over USB 3: unplug the dock, wait 5 s, plug it into the same socket and rerun."

echo; echo "== download through $nic while you move the mouse in circles for $secs s ..."
out=$(mktemp)
curl -s ${RATE:+--limit-rate $RATE} --max-time $((secs + 3)) --interface "$nic" -o /dev/null -w '%{http_code} %{speed_download}\n' "$url" > "$out" &
sleep 2
python3 "$here/mouse-latency.py" "$secs"
wait
bps=$(cat "$out"); rm -f "$out"
[ -n "$bps" ] && echo "Ethernet download: $(echo "$bps" | awk '{printf "%.0f Mbit/s (HTTP %s)", $2*8/1e6, $1}')"
echo; echo "== new USB errors this boot:"; dmesg | grep -iE 'usb [3-6]-|xhci.*(error|halt|reset)|hub.*(reset|error)' | tail -5
