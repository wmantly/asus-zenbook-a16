#!/bin/sh
# Hotplug reliability on Type-C port0 (a600000): repeat plug/unplug, count how often
# USB never attaches although the Type-C partner (and DP alt mode) shows up.
#   sudo tools/usb-c-plug-trial.sh [trials] [wait_unplugged_s]
#   sudo AWAKE=1 tools/usb-c-plug-trial.sh ...   # keep a600000 + its xHCI runtime-active
# Writes a log with the kernel lines of each trial to ~/asus/usbc-trials-<mode>-<time>.txt
# (or $OUT).
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
n=${1:-6}; off=${2:-10}
C=/sys/devices/platform/soc@0/a600000.usb
X=$(ls -d $C/xhci-hcd.* | head -1)
partner=/sys/class/typec/port0/port0-partner
buses=$(for u in /sys/bus/usb/devices/usb*; do readlink -f "$u" | grep -q a600000 && basename "$u"; done)
mode=auto; [ "${AWAKE:-0}" = 1 ] && mode=awake
home=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
out=${OUT:-$home/asus/usbc-trials-$mode-$(date +%H%M).txt}

old_c=$(cat $C/power/control); old_x=$(cat $X/power/control)
restore() { echo "$old_c" > $C/power/control; echo "$old_x" > $X/power/control; }
trap 'restore; exit' INT TERM
if [ $mode = awake ]; then echo on > $C/power/control; echo on > $X/power/control; fi

attached() { for b in $buses; do s=$(cat /sys/bus/usb/devices/$b/${b#usb}-0:1.0/$b-port1/state 2>/dev/null); [ -n "$s" ] && [ "$s" != "not attached" ] && return 0; done; return 1; }
speeds() { for b in $buses; do for d in /sys/bus/usb/devices/${b#usb}-1*; do [ -e $d/speed ] && printf '%s=%sM ' "$(basename $d)" "$(cat $d/speed)"; done; done; }

{
echo "### plug trials on a600000 (Type-C port0), mode=$mode (a600000 control=$(cat $C/power/control)), $(uname -r), BIOS $(cat /sys/class/dmi/id/bios_version), $(date -Is)"
ok=0; fail=0
for i in $(seq 1 $n); do
  if [ -d $partner ]; then echo ">> trial $i: UNPLUG the dock from port0"; while [ -d $partner ]; do sleep 0.2; done; fi
  echo ">> unplugged; wait ${off} s ..."; sleep "$off"
  l0=$(dmesg | wc -l)
  echo ">> trial $i: PLUG the dock into port0 now"
  while [ ! -d $partner ]; do sleep 0.1; done
  t0=$(cut -d' ' -f1 /proc/uptime)
  r=FAIL; for k in $(seq 1 100); do attached && { r=OK; break; }; sleep 0.1; done
  t1=$(cut -d' ' -f1 /proc/uptime)
  sleep 3
  [ $r = OK ] && ok=$((ok+1)) || fail=$((fail+1))
  echo "trial $i: $r  (partner at ${t0}s, USB $( [ $r = OK ] && echo "attached after $(awk "BEGIN{printf \"%.1f\", $t1 - $t0}") s" || echo 'not attached after 10 s')); controller=$(cat $C/power/runtime_status); devices: $(speeds)"
  dmesg | tail -n +$((l0 + 1)) | grep -iE 'usb [0-9]+-|dwc3|xhci|ucsi|typec|phy|cdc_ncm|L2' | grep -vE 'Int endpoint|New USB device strings|Product:|Manufacturer:|SerialNumber:' | sed 's/^/    /'
done
echo "### result mode=$mode: OK $ok / FAIL $fail of $n"
} 2>&1 | tee "$out"
restore
chown "${SUDO_USER:-root}" "$out" 2>/dev/null
echo "saved $out"
