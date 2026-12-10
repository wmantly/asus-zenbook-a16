#!/bin/sh
# Make the mic-mute key LED follow the default microphone (no root).
# Needs write access to /sys/class/leds/orange:micmute/brightness, which
# zenbook-a16-support's 99-glymur-leds.rules grants to the video group.
set -e
cd "$(dirname "$0")"
[ -w /sys/class/leds/orange:micmute/brightness ] \
    || { echo "error: cannot write the micmute LED; are you in the video group?" >&2; exit 1; }
install -D -m755 zenbook-micmute-led "$HOME/.local/bin/zenbook-micmute-led"
install -D -m644 zenbook-micmute-led.service "$HOME/.config/systemd/user/zenbook-micmute-led.service"
systemctl --user daemon-reload
systemctl --user enable --now zenbook-micmute-led.service
echo "mic-mute LED: $(systemctl --user is-active zenbook-micmute-led.service)"
