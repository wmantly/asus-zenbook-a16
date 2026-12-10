#!/bin/sh
# Build + install wsa_unlimit for the running kernel and make the raised amp
# levels persistent. Re-run after every kernel rebuild. Undo: uninstall.sh.
set -e
cd "$(dirname "$0")"
K=$(uname -r)
make -C /lib/modules/$K/build M=$PWD modules
sudo install -D -m644 wsa_unlimit.ko /lib/modules/$K/updates/wsa_unlimit.ko
sudo depmod -a $K
sudo install -m644 wsa-unlimit.conf /etc/modprobe.d/wsa-unlimit.conf
sudo install -m644 99-wsa-unlimit.rules /etc/udev/rules.d/99-wsa-unlimit.rules
sudo udevadm control --reload
# user side: amp-level hook + tuning unit
install -D -m755 ../../config/audio/zenbook-amp-levels ~/.local/bin/zenbook-amp-levels
install -m644 ../../config/audio/omarchy-speaker-tuning.service ~/.config/systemd/user/omarchy-speaker-tuning.service
systemctl --user daemon-reload
# apply now
sudo rmmod wsa_unlimit 2>/dev/null || true
sudo modprobe wsa_unlimit
~/.local/bin/zenbook-amp-levels
echo "installed; amp levels:"; amixer -c 0 cget "name=WSA WSA_RX0 Digital Volume" | tail -1
