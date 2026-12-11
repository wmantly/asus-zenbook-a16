#!/bin/bash
# Measure per-cluster CPU power vs. frequency on battery, for an energy model
# (dynamic-power-coefficient) that turns on energy-aware scheduling.
# Run as root, on battery, screen on, hands off, browser closed. About 12 minutes.
# Writes results to ./cpu-power-calibration.txt (or $1).
set -u
[[ $EUID -eq 0 ]] || { echo "run as root"; exit 1; }
BAT=/sys/class/power_supply/qcom-battmgr-bat
[[ $(cat $BAT/status) == Discharging ]] || { echo "unplug the charger first"; exit 1; }
OUT=${1:-$PWD/cpu-power-calibration.txt}
CPUFREQ=/sys/devices/system/cpu/cpufreq
SETTLE=20; WINDOW=75

mount | grep -q debugfs || mount -t debugfs none /sys/kernel/debug
touch /run/zenbook-cpu-cap.pause
declare -A OMIN OMAX
for p in $CPUFREQ/policy*; do OMIN[$p]=$(cat $p/scaling_min_freq); OMAX[$p]=$(cat $p/scaling_max_freq); done
PIDS=()
cleanup() {
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null; done
  for p in "${!OMIN[@]}"; do echo "${OMIN[$p]}" > $p/scaling_min_freq; echo "${OMAX[$p]}" > $p/scaling_max_freq; done
  rm -f /run/zenbook-cpu-cap.pause
  [[ -x /usr/local/sbin/zenbook-cpu-cap ]] && /usr/local/sbin/zenbook-cpu-cap
}
trap cleanup EXIT INT TERM

{
echo "# cpu-power-calibration $(date -Is) $(uname -r)"
echo "# capacity: cpu0=$(cat /sys/devices/system/cpu/cpu0/cpu_capacity) cpu6=$(cat /sys/devices/system/cpu/cpu6/cpu_capacity) cpu12=$(cat /sys/devices/system/cpu/cpu12/cpu_capacity)"
for c in 0 6 12; do
  for d in /sys/kernel/debug/opp/cpu$c/opp:*; do
    [[ -d $d ]] || continue
    echo "opp cpu$c ${d##*opp:} $(cat $d/supply-0/u_volt_target 2>/dev/null || cat $d/supply-0/u_volt 2>/dev/null || echo ?)"
  done
done
} > "$OUT"
grep -c '^opp' "$OUT" | xargs echo "OPP rows:"

# all clusters at their lowest clock unless being measured
floor() { for p in $CPUFREQ/policy*; do echo 355200 > $p/scaling_min_freq; echo 355200 > $p/scaling_max_freq; done; }
pin() { local p=$CPUFREQ/$1 f=$2; echo "$f" > $p/scaling_max_freq; echo "$f" > $p/scaling_min_freq; }
avgpower() {  # mean battery draw in mW over WINDOW seconds
  local s=0 i
  for ((i = 0; i < WINDOW; i++)); do s=$((s - $(cat $BAT/power_now))); sleep 1; done
  echo $((s / WINDOW / 1000))
}
measure() {  # policy freq cpus...
  local pol=$1 f=$2; shift 2
  floor; pin "$pol" "$f"
  PIDS=()
  for c in "$@"; do taskset -c "$c" sh -c 'while :; do :; done' & PIDS+=($!); done
  sleep $SETTLE
  local mw; mw=$(avgpower)
  kill "${PIDS[@]}" 2>/dev/null; wait 2>/dev/null; PIDS=()
  echo "load $pol $f ncpu=$# mW=$mw" | tee -a "$OUT"
}

floor; sleep $SETTLE
echo "idle all-min mW=$(avgpower)" | tee -a "$OUT"
for f in 1209600 2496000 3609600; do measure policy0 "$f" 1 2 3 4; done
for f in 1382400 3033600 4454400; do measure policy6 "$f" 7 8 9 10; done
floor; sleep $SETTLE
echo "idle all-min mW=$(avgpower)" | tee -a "$OUT"
echo "done: $OUT"
