#!/bin/sh
# One-time GRUB test boot (id zenbook-a16-test) for the newest A16 kernel, with a modified
# copy of its device tree. Kernel options are unchanged.
#
#   sudo tools/test-boot-setup.sh parkmode-ss   # DWC3 park mode off for SuperSpeed on a600000
#   sudo tools/test-boot-setup.sh parkmode-hs   # ... for high speed (FixItFoundry#24 follow-up)
#   sudo tools/test-boot-setup.sh cluster-idle  # cluster_cl5 min-residency 9000 us (was 1000 s)
#
# parkmode-*: the dock/mouse lag test for FixItFoundry#24 (Type-C port 0 = usb@a600000);
#   after booting it, run: sudo tools/parkmode-check.sh
# cluster-idle: lets CPU clusters sleep while awake. Tried 2026-12-11 on BIOS 314: no freeze
#   in ~20 min but ~0.5 W more than the normal boot (see docs/issues-and-fixes.md).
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
  *) echo "usage: $0 parkmode-ss|parkmode-hs|cluster-idle"; rm -f /boot/dtb-test; exit 1 ;;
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
