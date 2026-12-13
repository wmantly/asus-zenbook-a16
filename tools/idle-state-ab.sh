#!/bin/sh
# Idle power plus CPU cluster/system idle-state statistics over one window, for comparing
# a normal boot with `tools/test-boot-setup.sh idle-states` (or cluster-idle).
#   sudo tools/idle-state-ab.sh [minutes] [label]        (default 10 min)
# Run it on battery, on an idle desktop, at the same brightness and with the same apps open
# on both boots; don't touch the laptop during the window. Screen dimming is held off.
# Writes ~/asus/idle-<label>-<date>.txt (the invoking user's home).
#
# Per domain state (from /sys/kernel/debug/pm_genpd): entries during the window, how many the
# firmware rejected, and "early" = entries that ended before the state's minimum residency
# (genpd's "above": the state was too deep for the idle period, so its entry/exit cost was
# wasted). The power numbers come from tools/spel-meter.sh.
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
if [ -z "$IDLE_AB_INHIBITED" ]; then
  IDLE_AB_INHIBITED=1 exec systemd-inhibit --what=idle --who=idle-state-ab --why="idle A/B" "$0" "$@"
fi
mins=${1:-10}; label=${2:-$(uname -r | cut -c1-5)}
here=$(cd "$(dirname "$0")" && pwd)
home=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
out="$home/asus/idle-$label-$(date +%m%d-%H%M).txt"
G=/sys/kernel/debug/pm_genpd
doms=$(cd $G && ls -d power-domain-cpu-cluster* power-domain-system 2>/dev/null)
[ -n "$doms" ] || { echo "no CPU power domains in $G"; exit 1; }
# one line per state: <domain> <state> <usage> <rejected> <above> <below> <time_ms>
snap() {
  for d in $doms; do
    awk -v d=$d 'NR>1 && NF>=6 {print d, $1, $3, $4, $5, $6, $2}' $G/$d/idle_states
  done
}
{
echo "# idle-state A/B: $label, $(uname -r), $(date '+%F %T')"
echo "# DT states:"
for n in /proc/device-tree/cpus/domain-idle-states/*/; do
  [ -e "$n/arm,psci-suspend-param" ] || continue
  printf '#   %-18s param=0x%s min-residency=%s us\n' "$(basename $n)" \
    "$(od -An -tx4 --endian=big $n/arm,psci-suspend-param | tr -d ' ')" \
    "$(od -An -tu4 --endian=big $n/min-residency-us | tr -d ' ')"
done
} | tee "$out"
echo "settling 30 s, then measuring $mins min; don't touch the laptop" >&2
sleep 30
a=$(snap)
LOG="$out" "$here/spel-meter.sh" $((mins * 60)) "$label" >/dev/null
b=$(snap)
{
printf '\n%-28s %-6s %9s %9s %9s %7s %10s\n' domain state entries rejected early early% "residency%"
echo "$a" | while read d s u r ab be t; do
  set -- $(echo "$b" | awk -v d=$d -v s=$s '$1==d && $2==s {print $3, $4, $5, $7}')
  du=$(($1 - u)); dr=$(($2 - r)); da=$(($3 - ab)); dt=$(($4 - t))
  pct=0; [ $du -gt 0 ] && pct=$((100 * da / du))
  printf '%-28s %-6s %9d %9d %9d %6d%% %9d%%\n' $d $s $du $dr $da $pct $((dt / (mins * 600)))
done
} | tee -a "$out"
echo; echo "saved $out"
