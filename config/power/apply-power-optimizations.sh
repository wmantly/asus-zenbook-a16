#!/bin/bash
# Persistent power & battery optimizations for ASUS Zenbook A16 (UX3607OA, Glymur).
# Usage:
#   sudo bash apply-power-optimizations.sh           # Install and apply all optimizations
#   sudo bash apply-power-optimizations.sh --revert  # Remove all installed configs

set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Please run as root (e.g. sudo bash $0)" >&2
  exit 1
fi

TMPFILES_CONF="/etc/tmpfiles.d/zenbook-a16-power-tuning.conf"
UDEV_RULES="/etc/udev/rules.d/91-zenbook-a16-pcie-pm.rules"
SYSCTL_CONF="/etc/sysctl.d/99-zenbook-a16-power.conf"
NM_CONF="/etc/NetworkManager/conf.d/99-wifi-powersave-on.conf"
CAP_BIN="/usr/local/sbin/zenbook-cpu-cap"
CAP_RULES="/etc/udev/rules.d/91-zenbook-a16-cpu-cap.rules"
USBC_RULES="/etc/udev/rules.d/91-zenbook-a16-typec0-awake.rules"
CAP_UNIT="/etc/systemd/system/zenbook-cpu-cap.service"
HERE="$(cd "$(dirname "$0")" && pwd)"

if [[ "${1:-}" == "--revert" ]]; then
  echo "Reverting Zenbook A16 power optimizations..."
  systemctl disable zenbook-cpu-cap.service 2>/dev/null || true
  [[ -x "$CAP_BIN" ]] && "$CAP_BIN" full
  rm -f "$TMPFILES_CONF" "$UDEV_RULES" "$SYSCTL_CONF" "$NM_CONF" "$CAP_BIN" "$CAP_RULES" "$CAP_UNIT" "$USBC_RULES"
  systemctl daemon-reload
  udevadm control --reload-rules
  sysctl --system >/dev/null
  systemctl reload NetworkManager 2>/dev/null || true
  echo "Removed config files. Reboot (or manually reset sysfs values) to restore defaults."
  exit 0
fi

echo "=== Installing persistent power & battery configurations ==="

# 1. CPU governor (schedutil), PCIe ASPM (powersupersave: L1.1/L1.2 too; NVMe link sleeps deeper,
#    measured ~0.2 W less on the SoC meters, 4 of 4 A/B pairs), and battery charge limits (75-80%)
# Note: charge_control_end_threshold is written before start_threshold so start <= end holds.
cat >"$TMPFILES_CONF" <<'EOF'
# ASUS Zenbook A16 (UX3607OA) power & battery tuning
w /sys/devices/system/cpu/cpufreq/policy*/scaling_governor - - - - schedutil
w /sys/module/pcie_aspm/parameters/policy - - - - powersupersave
w /sys/class/power_supply/qcom-battmgr-bat/charge_control_end_threshold - - - - 80
w /sys/class/power_supply/qcom-battmgr-bat/charge_control_start_threshold - - - - 75
EOF

# 2. PCIe runtime PM for Qualcomm Wi-Fi 7 (0004:01:00.0) and Samsung PM9C1a NVMe (0005:01:00.0)
cat >"$UDEV_RULES" <<'EOF'
# Enable PCIe runtime PM (D3hot/D3cold when idle) on Zenbook A16 endpoints
ATTR{[dmi/id]board_name}=="UX3607OA", GOTO="zenbook_a16_pcie_pm_start"
GOTO="zenbook_a16_pcie_pm_end"
LABEL="zenbook_a16_pcie_pm_start"

ACTION=="add|bind|change", SUBSYSTEM=="pci", KERNEL=="0004:01:00.0|0005:01:00.0", \
  ATTR{power/control}="auto"

LABEL="zenbook_a16_pcie_pm_end"
EOF

# 3. Sysctl tweaks: disable NMI watchdog and lengthen dirty page writeback interval
cat >"$SYSCTL_CONF" <<'EOF'
kernel.nmi_watchdog = 0
vm.dirty_writeback_centisecs = 1500
EOF

# 4. Re-enable Wi-Fi power save in NetworkManager (overrides wifi-powersave-off.conf)
cat >"$NM_CONF" <<'EOF'
[connection]
wifi.powersave = 3
EOF

# 5. CPU clock caps: full on AC, mild on battery, strong in Power Saver
#    (watcher service follows the profile; udev rule follows the charger)
install -m 0755 "$HERE/zenbook-cpu-cap" "$CAP_BIN"
cat >"$CAP_RULES" <<'EOF'
SUBSYSTEM=="power_supply", ACTION=="change", RUN+="/usr/local/sbin/zenbook-cpu-cap"
EOF
cat >"$CAP_UNIT" <<'EOF'
[Unit]
Description=Zenbook A16: CPU clock caps from power profile and charger
After=power-profiles-daemon.service dbus.service
Wants=power-profiles-daemon.service

[Service]
ExecStart=/usr/local/sbin/zenbook-cpu-cap --watch
Restart=always
RestartSec=5

[Install]
# graphical.target, not multi-user.target: power-profiles-daemon orders itself
# After=multi-user.target, so multi-user + After=ppd is a cycle and systemd
# drops this job at boot.
WantedBy=graphical.target
EOF
systemctl daemon-reload
systemctl reenable zenbook-cpu-cap.service
systemctl restart zenbook-cpu-cap.service

# Type-C port0 USB (a600000) stays runtime-active. Runtime-suspended, it misses the first
# hotplug of a boot: DP alt mode comes up but USB never attaches ("dwc3-qcom a600000.usb:
# port-1 HS-PHY not in L2"), because the port already reports data role "host" from boot,
# so there is no role change to wake it. Kept awake, the first plug works.
# Measured cost ~55 mW (2 SPEL A/B pairs). FixItFoundry#19.
cat > "$USBC_RULES" <<'EOF'
ACTION!="remove", SUBSYSTEM=="platform", KERNEL=="a600000.usb", ATTR{power/control}="on"
ACTION!="remove", SUBSYSTEM=="platform", KERNEL=="xhci-hcd.*", KERNELS=="a600000.usb", ATTR{power/control}="on"
EOF

echo "=== Applying settings now ==="
systemd-tmpfiles --create "$TMPFILES_CONF"
udevadm control --reload-rules
udevadm trigger --subsystem-match=pci --action=change
udevadm trigger --subsystem-match=platform --action=change --sysname-match=a600000.usb --sysname-match="xhci-hcd.*"
sysctl -p "$SYSCTL_CONF" >/dev/null
systemctl reload NetworkManager 2>/dev/null || true
iw dev wlP4p1s0 set power_save on 2>/dev/null || true
"$CAP_BIN"

echo ""
echo "=== Verification ==="
echo "CPU governors:"
head -n 1 /sys/devices/system/cpu/cpufreq/policy*/scaling_governor
echo "PCIe ASPM policy: $(cat /sys/module/pcie_aspm/parameters/policy)"
echo "PCIe runtime PM:"
for d in 0004:01:00.0 0005:01:00.0; do
  echo "  $d: $(cat /sys/bus/pci/devices/$d/power/control)"
done
echo "Battery charge thresholds: start=$(cat /sys/class/power_supply/qcom-battmgr-bat/charge_control_start_threshold)% end=$(cat /sys/class/power_supply/qcom-battmgr-bat/charge_control_end_threshold)%"
echo "Wi-Fi power save: $(iw dev wlP4p1s0 get power_save 2>/dev/null || echo unknown)"
echo "CPU max clocks: $(cat /sys/devices/system/cpu/cpufreq/policy*/scaling_max_freq | tr '\n' ' ')(kHz; capped on battery)"
echo "NMI watchdog: $(sysctl -n kernel.nmi_watchdog), dirty_writeback_centisecs: $(sysctl -n vm.dirty_writeback_centisecs)"
echo ""
echo "Done! Tip: You can also switch eDP-1 to 60 Hz on battery via KDE Display Settings or:"
echo "  kscreen-doctor output.eDP-1.mode.2"
