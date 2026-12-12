#!/bin/sh
# Snapshot of both Type-C USB controllers (a600000 = port0, a800000 = port1) for bug reports.
# Read-only.  sudo tools/usb-c-state.sh [label] > file
[ "$(id -u)" = 0 ] || { echo "run with sudo (debugfs)"; exit 1; }
echo "### usb-c-state ${1:-} $(date -Is)"
echo "kernel: $(uname -r)  BIOS: $(cat /sys/class/dmi/id/bios_version)  uptime: $(cut -d' ' -f1 /proc/uptime) s"
echo "cmdline: $(cat /proc/cmdline)"

echo; echo "== Type-C ports (UCSI)"
for p in /sys/class/typec/port[0-9]; do
  echo "$(basename $p): data=$(cat $p/data_role) power=$(cat $p/power_role) orientation=$(cat $p/orientation 2>/dev/null) partner=$([ -d $p/$(basename $p)-partner ] && echo yes || echo no)"
  pp=$p/$(basename $p)-partner
  [ -d $pp ] && for a in $pp/$(basename $p)-partner.*; do [ -d "$a" ] && echo "   altmode $(cat $a/svid 2>/dev/null) active=$(cat $a/active 2>/dev/null) mode=$(cat $a/mode 2>/dev/null)"; done
done

for c in a600000 a800000; do
  d=/sys/devices/platform/soc@0/$c.usb
  echo; echo "== $c.usb"
  echo "runtime: $(cat $d/power/runtime_status) control=$(cat $d/power/control) usage=$(cat $d/power/runtime_usage 2>/dev/null) active_kids=$(cat $d/power/runtime_active_kids 2>/dev/null) autosuspend=$(cat $d/power/autosuspend_delay_ms 2>/dev/null) err=$(cat $d/power/runtime_error 2>/dev/null)"
  for x in $d/xhci-hcd.*; do [ -d "$x" ] && echo "$(basename $x): $(cat $x/power/runtime_status) control=$(cat $x/power/control)"; done
  for u in /sys/bus/usb/devices/usb*; do readlink -f $u | grep -q $c || continue
    echo "$(basename $u): speed=$(cat $u/speed) runtime=$(cat $u/power/runtime_status)"
    for pt in $u/*-0:1.0/usb*-port*; do [ -d "$pt" ] && echo "   $(basename $pt): state=$(cat $pt/state 2>/dev/null) link=$(cat $pt/link_state 2>/dev/null) connect_type=$(cat $pt/connect_type 2>/dev/null) over_current=$(cat $pt/over_current_count 2>/dev/null) runtime=$(cat $pt/power/runtime_status 2>/dev/null)"; done
  done
  for ph in $(ls $d | sed -n 's/^supplier:platform:\(.*\.phy\)$/\1/p; s/^supplier:phy:phy-\(.*\.phy\)\.[0-9]*$/\1/p' | sort -u); do
    pd=/sys/devices/platform/soc@0/$ph
    echo "phy $ph: $(cat $pd/power/runtime_status 2>/dev/null) control=$(cat $pd/power/control 2>/dev/null) usage=$(cat $pd/power/runtime_usage 2>/dev/null)"
  done
  db=/sys/kernel/debug/usb/$c.usb
  if [ -d $db ]; then
    for f in mode link_state lsp; do [ -r $db/$f ] && echo "debugfs $f: $(cat $db/$f 2>&1 | tr '\n' ' ')"; done
    for f in $db/port*/link_state; do [ -r "$f" ] && echo "debugfs ${f#$db/}: $(cat $f 2>&1)"; done
    grep -E '^(GSTS|GUSB2PHYCFG|GUSB3PIPECTL|GUCTL1|GCTL|DSTS|DCTL|PORTSC|GDBGLTSSM|GDBGLSP|GDBGFIFOSPACE)' $db/regdump 2>/dev/null | sed 's/^/regdump /'
  fi
done

echo; echo "== lsusb -t"; lsusb -t
echo; echo "== dmesg: USB / Type-C / DP (last 80)"
dmesg | grep -iE 'usb [0-9]+-|dwc3|xhci|ucsi|typec|pmic_glink|phy|cdc_ncm|ax88179|r8152|msm_dp' | tail -80
