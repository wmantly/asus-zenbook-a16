#!/bin/sh
# Set up a one-time GRUB test boot (id zenbook-a16-test) for the newest A16 kernel:
#   - msm.psr_enabled=1                   (panel self refresh, power test)
#   - DTB with DWC3 park mode disabled on both Type-C USB controllers
#     (snps,parkmode-disable-ss-quirk + -hs-quirk), for the dock/mouse lag test
# The next reboot boots it once; the one after returns to the normal entry.
# Undo completely: sudo rm /etc/default/zenbook-a16-test /boot/dtb-test && sudo update-grub
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
here=$(cd "$(dirname "$0")/.." && pwd)
rel=$(ls /boot/vmlinuz-*ZenbookA16* | sed 's#/boot/vmlinuz-##' | sort -t- -k3 | tail -1)
install -m 0755 "$here/config/boot/06_zenbook_a16_short" /etc/grub.d/06_zenbook_a16_short
cp "/boot/dtb-$rel" /boot/dtb-test
for n in /soc@0/usb@a600000 /soc@0/usb@a800000; do
  fdtput -t s /boot/dtb-test "$n" snps,parkmode-disable-ss-quirk ""
  fdtput -t s /boot/dtb-test "$n" snps,parkmode-disable-hs-quirk ""
done
cat > /etc/default/zenbook-a16-test <<CONF
NAME="PSR + USB parkmode"
OPTIONS="msm.psr_enabled=1"
DTB="/boot/dtb-test"
CONF
update-grub 2>&1 | tail -2
grub-reboot zenbook-a16-test
echo; grep -A5 "parkmode test" /boot/grub/grub.cfg | grep -E "menuentry|linux|devicetree"
echo; echo "Ready: the next reboot uses the test entry once ($rel)."
