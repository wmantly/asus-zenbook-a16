#!/bin/sh
# Readable GRUB menu and a boot splash on the Zenbook A16's 2880x1800 panel.
# Run as root:  sudo config/boot/boot-look.sh
#
# - GRUB: Breeze theme, rendered at 1280x800 (the theme's fonts are sized for
#   ~1080p; at native 2880x1800 the text is tiny). Falls back to 1440x900,
#   1920x1200, then 'auto' if the firmware doesn't offer that mode.
# - Plymouth: Breeze splash, enabled with 'splash' on the A16 kernel command
#   line (/etc/kernel/cmdline, which zenbook-a16-support's GRUB entries use).
# - Menu cleanup: short titles ('Linux 7.3.6 (2026-12-09)'), newest first and
#   above Windows (06_zenbook_a16_short); Debian's 10_linux/20_linux_xen
#   entries, which boot without the A16 device tree, are switched off; no
#   Debian wallpaper behind GRUB's 'Booting ...' screen.
# - Makes the newest installed A16 kernel the GRUB default.
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }

apt-get install -y grub-theme-breeze plymouth-theme-breeze

THEME=$(ls /usr/share/grub/themes/breeze/theme.txt 2>/dev/null || true)
[ -n "$THEME" ] || { echo "breeze GRUB theme not found" >&2; exit 1; }
cat > /etc/default/grub.d/50-zenbook-a16-look.cfg <<CFG
# Readable menu on the 2880x1800 panel (zenbook boot-look.sh).
GRUB_THEME="$THEME"
GRUB_GFXMODE="1280x800,1440x900,1920x1200,auto"
GRUB_TIMEOUT_STYLE=menu
# Empty but set: 05_debian_theme then skips the Debian wallpaper.
GRUB_BACKGROUND=""
CFG

# Short-title hook in place of FixItFoundry's 41_zenbook_a16; drop Debian's
# generic entries. dpkg-statoverride keeps these modes across package updates.
install -m755 "$(dirname "$0")/06_zenbook_a16_short" /etc/grub.d/06_zenbook_a16_short
for f in 41_zenbook_a16 10_linux 20_linux_xen; do
    [ -e "/etc/grub.d/$f" ] || continue
    dpkg-statoverride --list "/etc/grub.d/$f" >/dev/null || dpkg-statoverride --update --add root root 0644 "/etc/grub.d/$f"
done

# Default to the newest A16 kernel (version-sorted build date).
NEWEST=$(ls -d /usr/lib/modules/*/zenbook-a16-boot.json | sed 's|/usr/lib/modules/||; s|/zenbook-a16-boot.json||' | sort -V | tail -1)
sed -i "s|^GRUB_DEFAULT=.*|GRUB_DEFAULT='zenbook-a16-$NEWEST'|" /etc/default/grub.d/99-zenbook-a16-default.cfg
echo "GRUB default: zenbook-a16-$NEWEST"

# 'splash' for Plymouth (keep everything else on the line).
grep -qw splash /etc/kernel/cmdline || sed -i 's/\bquiet\b/quiet splash/' /etc/kernel/cmdline
grep -qw splash /etc/kernel/cmdline || sed -i 's/$/ splash/' /etc/kernel/cmdline
echo "cmdline: $(cat /etc/kernel/cmdline)"

plymouth-set-default-theme breeze
update-initramfs -u -k all
update-grub
grep -E "^menuentry" /boot/grub/grub.cfg
