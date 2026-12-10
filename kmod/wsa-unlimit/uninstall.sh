#!/bin/sh
# Back to the stock -3 dB cap and UCM 81/77 levels.
sudo rm -f /etc/udev/rules.d/99-wsa-unlimit.rules /etc/modprobe.d/wsa-unlimit.conf /lib/modules/$(uname -r)/updates/wsa_unlimit.ko
sudo depmod -a; sudo udevadm control --reload
sudo rmmod wsa_unlimit 2>/dev/null || true
for c in WSA WSA2; do amixer -c 0 -q cset "name=$c WSA_RX0 Digital Volume" 81; amixer -c 0 -q cset "name=$c WSA_RX1 Digital Volume" 77; done
echo "stock cap restored (the tuning unit's amp hook is a no-op without the module)"
