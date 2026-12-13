#!/bin/sh
# One-time GRUB test boot (id zenbook-a16-test) for the newest A16 kernel, with a modified
# copy of its device tree. Kernel options are unchanged.
#
#   sudo tools/test-boot-setup.sh parkmode-ss   # DWC3 park mode off for SuperSpeed on a600000
#   sudo tools/test-boot-setup.sh parkmode-hs   # ... for high speed (FixItFoundry#24 follow-up)
#   sudo tools/test-boot-setup.sh cluster-idle  # cluster_cl5 min-residency 9000 us (was 1000 s)
#   sudo tools/test-boot-setup.sh idle-states   # Windows' idle states: CL4 + CL5, SS1, no DRIPS while awake
#
# parkmode-*: the dock/mouse lag test for FixItFoundry#24 (Type-C port 0 = usb@a600000);
#   after booting it, run: sudo tools/parkmode-check.sh
# cluster-idle: lets CPU clusters sleep while awake. Tried 2026-12-11 on BIOS 314: no freeze
#   in ~20 min but ~0.5 W more than the normal boot (see docs/issues-and-fixes.md).
# idle-states: the states the A16's ACPI tables give Windows (from zenbook-a16-dkms device-tree
#   patch 0018): a light cluster state CL4 (psci 0x01000044, 2.5 ms min residency, 350/500 us
#   entry/exit) under CL5, and SS1 (0x02000154, 7.5 ms) under DRIPS for the system domain.
#   v7.3 has no "system-state" property, so DRIPS gets FixItFoundry's 1000 s min residency
#   instead: runtime idle never picks it, s2idle ignores min residency and still uses it.
#   Measure both boots with: sudo tools/idle-state-ab.sh 10 <label>
#   Tried 2026-12-13: works, maybe -70 mW with video, within noise; not adopted (issues-and-fixes.md).
#
# The next reboot boots it once; the one after returns to the normal entry.
# Undo completely: sudo rm /etc/default/zenbook-a16-test /boot/dtb-test && sudo update-grub
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
mode=${1:-parkmode-ss}
here=$(cd "$(dirname "$0")/.." && pwd)
rel=$(ls /boot/vmlinuz-*ZenbookA16* | sed 's#/boot/vmlinuz-##' | sort -t- -k3 | tail -1)
install -m 0755 "$here/config/boot/06_zenbook_a16_short" /etc/grub.d/06_zenbook_a16_short
cp "/boot/dtb-$rel" /boot/dtb-test
case $mode in
  parkmode-ss|parkmode-hs)
    q=${mode#parkmode-}
    # zero-length boolean, like "snps,parkmode-disable-ss-quirk;" in a .dts
    fdtput -t x /boot/dtb-test /soc@0/usb@a600000 "snps,parkmode-disable-$q-quirk"
    name="USB parkmode $q" ;;
  cluster-idle)
    fdtput -t u /boot/dtb-test /cpus/domain-idle-states/cluster-sleep-0 min-residency-us 9000
    name="cluster idle" ;;
  idle-states)
    f=/boot/dtb-test; I=/cpus/domain-idle-states
    max=$(dtc -I dtb -O dts $f 2>/dev/null | sed -n 's/.*phandle = <0x\([0-9a-f]*\)>.*/\1/p' |
          while read h; do echo $((0x$h)); done | sort -n | tail -1)
    cl4=$((max + 1)); ss1=$((max + 2))
    cl5=$(fdtget -t u $f $I/cluster-sleep-0 phandle); ss3=$(fdtget -t u $f $I/domain-sleep-0 phandle)
    fdtput -c $f $I/cluster-sleep-cl4 $I/domain-sleep-ss1
    for n in cluster-sleep-cl4:1000044:350:500:2500:$cl4 domain-sleep-ss1:2000154:250:250:7500:$ss1; do
      IFS=: read node param entry exit res ph <<EOF
$n
EOF
      fdtput -t s $f $I/$node compatible domain-idle-state
      fdtput -t x $f $I/$node arm,psci-suspend-param $param
      fdtput -t u $f $I/$node entry-latency-us $entry
      fdtput -t u $f $I/$node exit-latency-us $exit
      fdtput -t u $f $I/$node min-residency-us $res
      fdtput -t u $f $I/$node phandle $ph
    done
    fdtput -t u $f $I/cluster-sleep-0 min-residency-us 9000
    fdtput -t u $f $I/domain-sleep-0 min-residency-us 1000000000
    for c in 0 1 2; do fdtput -t u $f /psci/power-domain-cpu-cluster$c domain-idle-states $cl4 $cl5; done
    fdtput -t u $f /psci/power-domain-system domain-idle-states $ss1 $ss3
    name="idle states" ;;
  *) echo "usage: $0 parkmode-ss|parkmode-hs|cluster-idle|idle-states"; rm -f /boot/dtb-test; exit 1 ;;
esac
cat > /etc/default/zenbook-a16-test <<CONF
NAME="$name"
OPTIONS=""
DTB="/boot/dtb-test"
CONF
update-grub 2>&1 | tail -2
grub-reboot zenbook-a16-test
echo; grep -A8 "menuentry .*$name test" /boot/grub/grub.cfg | grep -E "menuentry|devicetree"
echo; echo "Ready: the next reboot uses the test entry once ($rel, $name)."
