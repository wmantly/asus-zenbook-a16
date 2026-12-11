#!/bin/sh
# Install the Zenbook A16 (UX3607OA) speaker tuning for the current user.
# Needs no root.
#
#   config/audio/install.sh
#
# Requires the A16 kernel + support packages from
# https://github.com/FixItFoundry/zenbook-a16-linux (zenbook-a16-support ships
# the UCM2 speaker profile this chain sits on top of).
#
# Existing files are backed up as <file>.bak-<timestamp>. The amp-cap module
# (kmod/wsa-unlimit) is NOT installed here: it is an explicit opt-in, see its
# README section in the top-level README.
set -e
cd "$(dirname "$0")"
TS=$(date +%Y%m%d-%H%M%S)

die() { echo "error: $*" >&2; exit 1; }
put() {  # put SRC DEST MODE
    if [ -e "$2" ] && ! cmp -s "$1" "$2"; then cp -a "$2" "$2.bak-$TS"; echo "  backup: $2.bak-$TS"; fi
    install -D -m "$3" "$1" "$2"; echo "  installed: $2"
}

# --- checks -----------------------------------------------------------------
grep -q 'zenbook-a16-ux3607oa' /proc/device-tree/compatible 2>/dev/null \
    || echo "warning: this does not look like a UX3607OA; the tuning is measured for that machine"
command -v pipewire >/dev/null || die "pipewire not found"
command -v pactl    >/dev/null || die "pactl not found (pipewire-pulse / pulseaudio-utils)"
command -v amixer   >/dev/null || die "amixer not found (alsa-utils)"
LSP=""; for d in /usr/lib/lv2 /usr/local/lib/lv2 /usr/lib64/lv2 "$HOME/.lv2"; do
    [ -d "$d/lsp-plugins.lv2" ] && LSP="$d/lsp-plugins.lv2"; done
[ -n "$LSP" ] || die "LSP Plugins LV2 not found (Debian: lsp-plugins-lv2)"
echo "pipewire $(pipewire --version | sed -n 's/.*libpipewire //p'), LSP at $LSP"

# --- system: UCM2 speaker profile (from FixItFoundry's zenbook-a16-support) --
[ -f /usr/share/alsa/ucm2/Qualcomm/zenbook-a16/HiFi.conf ] || die "A16 UCM2 profile missing.
  Install zenbook-a16-support from https://github.com/FixItFoundry/zenbook-a16-linux
  (Omarchy: asus-zenbook-a16-support) and reboot, then re-run this."
echo "UCM2 profile: present"

# --- user: PipeWire chain, WirePlumber rule, systemd unit, amp hook ---------
echo "User files:"
C=${XDG_CONFIG_HOME:-$HOME/.config}
put omarchy-speaker-tuning.conf   "$C/pipewire/omarchy-speaker-tuning.conf" 644
put 90-tuning.conf                "$C/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf" 644
put 50-zenbook-speakers.conf      "$C/wireplumber/wireplumber.conf.d/50-zenbook-speakers.conf" 644
put omarchy-speaker-tuning.service "$C/systemd/user/omarchy-speaker-tuning.service" 644
put zenbook-amp-levels            "$HOME/.local/bin/zenbook-amp-levels" 755
put zenbook-speaker-idle          "$HOME/.local/bin/zenbook-speaker-idle" 755
put zenbook-speaker-idle.service  "$C/systemd/user/zenbook-speaker-idle.service" 644

systemctl --user daemon-reload
systemctl --user restart wireplumber
systemctl --user enable omarchy-speaker-tuning.service >/dev/null
systemctl --user enable zenbook-speaker-idle.service >/dev/null
systemctl --user restart omarchy-speaker-tuning.service
sleep 4
echo
pactl info | grep -i 'default sink' || true
echo "Done. 'Default Sink' should be omarchy_speaker_tuning (\"Laptop Speakers\")."
echo "Variants: config/audio/variants/ (copy over 90-tuning.conf, restart the unit)."
