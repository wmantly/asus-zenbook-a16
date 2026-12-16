#!/bin/sh
# Make the mic-mute key LED follow the default microphone.
# Installs a udev rule (sudo) granting the video group write access to the LED,
# whose name changed in pkg17 (orange:micmute -> platform::micmute), then the
# user service.
set -e
cd "$(dirname "$0")"
sudo install -m644 98-zenbook-micmute.rules /etc/udev/rules.d/98-zenbook-micmute.rules
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=leds --sysname-match='*:micmute' --action=change
sudo udevadm settle
led=$(ls -d /sys/class/leds/*:micmute 2>/dev/null | head -1)
[ -n "$led" ] && [ -w "$led/brightness" ] \
    || { echo "error: cannot write the micmute LED; are you in the video group?" >&2; exit 1; }
install -D -m755 zenbook-micmute-led "$HOME/.local/bin/zenbook-micmute-led"
install -D -m644 zenbook-micmute-led.service "$HOME/.config/systemd/user/zenbook-micmute-led.service"
systemctl --user daemon-reload
systemctl --user enable zenbook-micmute-led.service
systemctl --user restart zenbook-micmute-led.service
echo "mic-mute LED ($led): $(systemctl --user is-active zenbook-micmute-led.service)"
