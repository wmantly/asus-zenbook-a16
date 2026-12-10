#!/bin/sh
# Install the Zenbook A16 (UX3607OA) webcam setup for the current user.
#
#   config/camera/install.sh            user part only (no root)
#   config/camera/install.sh --privacy  also install the camera-key privacy
#                                       switch (asks for sudo)
#
# Needs libcamera >= 0.7 with the PipeWire libcamera plugin (Debian 13:
# trixie-backports libcamera0.7, libcamera-ipa, gstreamer1.0-libcamera,
# pipewire >= 1.6). See config/camera/README.md for what each piece does.
set -e
cd "$(dirname "$0")"
TS=$(date +%Y%m%d-%H%M%S)

die() { echo "error: $*" >&2; exit 1; }
put() {  # put SRC DEST MODE
    if [ -e "$2" ] && ! cmp -s "$1" "$2"; then cp -a "$2" "$2.bak-$TS"; echo "  backup: $2.bak-$TS"; fi
    install -D -m "$3" "$1" "$2"; echo "  installed: $2"
}

# --- checks -----------------------------------------------------------------
command -v gst-inspect-1.0 >/dev/null || die "GStreamer tools not found (gstreamer1.0-tools)"
gst-inspect-1.0 libcamerasrc >/dev/null 2>&1 || die "libcamerasrc missing (gstreamer1.0-libcamera)"
gst-inspect-1.0 pipewiresink >/dev/null 2>&1 || die "pipewiresink missing (gstreamer1.0-pipewire)"
python3 -c 'import gi; gi.require_version("Gst", "1.0")' 2>/dev/null \
    || die "python3 GStreamer bindings missing (python3-gi, gir1.2-gstreamer-1.0)"
LIBCAM=$(gst-inspect-1.0 libcamerasrc 2>/dev/null | sed -n 's/^ *Version *//p' | head -1)
case $LIBCAM in 0.[0-6].*) die "libcamera $LIBCAM is too old; need >= 0.7 (trixie-backports)";; esac
echo "libcamera ${LIBCAM:-?}"

# --- libcamera tuning (0.7 'Adjust' algorithm; 0.4-era 'Lut' files break 0.7) -
put libcamera/ov02c10.yaml "$HOME/.config/libcamera/ipa/simple/ov02c10.yaml" 644
put libcamera/hm1092.yaml  "$HOME/.config/libcamera/ipa/simple/hm1092.yaml" 644

# --- relay + WirePlumber rule -------------------------------------------------
put zenbook-camera-relay "$HOME/.local/bin/zenbook-camera-relay" 755
put zenbook-camera-relay.service "$HOME/.config/systemd/user/zenbook-camera-relay.service" 644
put 60-no-libcamera-monitor.conf "$HOME/.config/wireplumber/wireplumber.conf.d/60-no-libcamera-monitor.conf" 644

# Old bridge from earlier versions of this repo.
if [ -e "$HOME/.config/systemd/user/laptop-camera.service" ]; then
    systemctl --user disable --now laptop-camera.service 2>/dev/null || true
    rm -f "$HOME/.config/systemd/user/laptop-camera.service" "$HOME/.local/bin/laptop-camera-bridge"
    echo "  removed old laptop-camera bridge"
fi

# --- portal: allow the camera for host (unsandboxed) apps ---------------------
# A stored "no" here makes Chrome report "Requested device not found".
if gdbus call --session -d org.freedesktop.impl.portal.PermissionStore \
        -o /org/freedesktop/impl/portal/PermissionStore \
        -m org.freedesktop.impl.portal.PermissionStore.SetPermission \
        devices true camera '' "['yes']" >/dev/null 2>&1; then
    echo "  portal camera permission for host apps: yes"
else
    echo "  warning: could not set the portal camera permission (no xdg-desktop-portal?)"
fi

systemctl --user daemon-reload
systemctl --user restart wireplumber
systemctl --user enable --now zenbook-camera-relay.service
echo "relay: $(systemctl --user is-active zenbook-camera-relay.service)"

# --- optional: camera-key privacy switch (root parts) -------------------------
if [ "${1:-}" = "--privacy" ]; then
    sudo install -m755 zenbook-camera-privacy /usr/local/sbin/zenbook-camera-privacy
    sudo install -m440 zenbook-camera-privacy.sudoers /etc/sudoers.d/zenbook-camera-privacy
    sudo visudo -cf /etc/sudoers.d/zenbook-camera-privacy
    put zenbook-camera-key "$HOME/.local/bin/zenbook-camera-key" 755
    sed "s|^Exec=.*|Exec=$HOME/.local/bin/zenbook-camera-key|" zenbook-camera-privacy.desktop \
        > "$HOME/.local/share/applications/zenbook-camera-privacy.desktop"
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
    echo "privacy switch installed. Bind the camera key once in KDE:"
    echo "  System Settings > Keyboard > Shortcuts > Add New > Application >"
    echo "  'Toggle Camera Privacy', then press the camera key."
fi

cat <<'EOF'

Chrome: enable chrome://flags/#enable-webrtc-pipewire-camera, restart Chrome,
and pick "Laptop Camera".
EOF
