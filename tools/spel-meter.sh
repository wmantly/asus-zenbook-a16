#!/bin/sh
# Per-domain power from the SoC's own energy meters (qcom-spel powercap). Read-only.
#   sudo tools/spel-meter.sh [seconds] [label]      (default 30 s)
# Prints the average mW of each domain: sys, soc, cl0-cl2 (CPU clusters), igpu, dgpu, nsp,
# mmcx (display/video), infra, dram, mdm, wlan, usb1-usb3. On the UX3607OA "wlan" (offset 0x4c)
# is really the OLED panel rail: it follows brightness and screen content, not Wi-Fi. No battery-gauge lag, so it works
# for short A/B tests at any load. Set LOG=file to also append the output to a file.
[ "$(id -u)" = 0 ] || { echo "run with sudo (energy_uj is root-only)"; exit 1; }
secs=${1:-30}; label=${2:-}
P=/sys/class/powercap
zones=$(cd $P && ls -d qcom-spel:0* 2>/dev/null | sort)
[ -n "$zones" ] || { echo "no qcom-spel powercap zones"; exit 1; }
bat=/sys/class/power_supply/qcom-battmgr-bat
snap() { for z in $zones; do echo "$z $(cat $P/$z/energy_uj 2>/dev/null || echo x)"; done; }
s1=$(snap); sleep "$secs"; s2=$(snap)
{
echo "== $(date '+%F %T') $label  (${secs}s, $(cat $bat/status), profile $(powerprofilesctl get 2>/dev/null), battery $(( $(tr -d - < $bat/power_now) / 1000 )) mW)"
echo "$s1" | while read z e1; do
  e2=$(echo "$s2" | awk -v z=$z '$1==z{print $2}')
  name=$(cat $P/$z/name)
  if [ "$e1" = x ] || [ "$e2" = x ]; then printf '  %-6s  (no meter)\n' "$name"; continue; fi
  d=$((e2 - e1)); [ $d -lt 0 ] && d=$((d + $(cat $P/$z/max_energy_range_uj)))
  printf '  %-6s %6d mW\n' "$name" $((d / secs / 1000))
done
} | tee -a "${LOG:-/dev/null}"
