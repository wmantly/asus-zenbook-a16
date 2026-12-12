#!/bin/sh
# Does a qcom-spel domain track the OLED backlight? Alternates brightness through KDE and
# reads the SoC energy meters at each level (FixItFoundry#25: is offset 0x4c "wlan" the panel?).
#   tools/spel-brightness-ab.sh [pairs] [seconds]      (default 3 pairs x 30 s)
# Run as your desktop user (NOT with sudo): brightness goes through KDE's D-Bus service,
# the meter readings use sudo (asks for the password once at the start).
# Writing /sys/class/backlight directly does not stick under KDE, so this uses D-Bus.
# Keep the screen static and Wi-Fi in one state; best on battery (charging moves the meters).
[ "$(id -u)" != 0 ] || { echo "run as your user, without sudo"; exit 1; }
pairs=${1:-3}; secs=${2:-30}
here=$(cd "$(dirname "$0")" && pwd)
Q=$(command -v qdbus6 || command -v qdbus)
D="org.kde.ScreenBrightness /org/kde/ScreenBrightness/display0"
get() { $Q $D org.freedesktop.DBus.Properties.Get org.kde.ScreenBrightness.Display Brightness; }
set_b() { $Q $D org.kde.ScreenBrightness.Display.SetBrightness "$1" 0 >/dev/null; }
orig=$(get); [ -n "$orig" ] || { echo "can't read brightness from KDE"; exit 1; }
lo=2000; hi=10000
BL=$(ls /sys/class/backlight/*/actual_brightness | head -1)
sudo -v || exit 1
# keep KDE from idle-dimming the screen while we measure
if [ -z "$INHIBITED" ]; then
  INHIBITED=1 exec systemd-inhibit --what=idle --who=spel-brightness-ab --why="power measurement" "$0" "$@"
fi
trap 'set_b $orig; exit' INT TERM
bat=$(ls -d /sys/class/power_supply/*/ | grep -E -- '-bat/$' | head -1)
echo "### spel brightness A/B via KDE: lo=$lo hi=$hi (of 10000), ${pairs}x${secs} s, $(cat ${bat}status), $(date -Is)"
for i in $(seq 1 $pairs); do
  for v in $lo $hi; do
    set_b $v; sleep 5
    # hold the level during the window (KDE fades and idle-dims) and log what the panel really got
    log=$(mktemp)
    ( end=$(($(date +%s) + secs)); while [ $(date +%s) -lt $end ]; do set_b $v; cat $BL >> $log; sleep 2; done ) &
    sudo "$here/spel-meter.sh" "$secs" "kde=$v pair $i" | grep -E '^(#|==)|  (sys|soc|wlan|infra|dram|igpu|mmcx) '
    wait
    echo "   backlight during window: $(sort -n $log | head -1)..$(sort -n $log | tail -1) (of $(cat ${BL%/*}/max_brightness))"; rm -f $log
  done
done
set_b $orig
echo "### done, brightness restored to $orig"
