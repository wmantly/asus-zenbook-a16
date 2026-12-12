#!/bin/sh
# PCIe ASPM / L1 substates state of the Wi-Fi (0004) and NVMe (0005) links, in the order
# FixItFoundry#25 asked for: sysfs first (before lspci wakes anything), then lspci, then boot log.
#   sudo tools/pcie-l1ss-report.sh > file
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
echo "### pcie-l1ss-report $(date -Is), uptime $(cut -d' ' -f1 /proc/uptime) s"
echo "uname: $(uname -r)"; echo "cmdline: $(cat /proc/cmdline)"
echo "aspm policy: $(cat /sys/module/pcie_aspm/parameters/policy)"
echo "services: tlp=$(systemctl is-active tlp) tuned=$(systemctl is-active tuned) power-profiles-daemon=$(systemctl is-active power-profiles-daemon)"
echo "aspm policy set at boot by: $(grep -h pcie_aspm /etc/tmpfiles.d/*.conf /usr/lib/tmpfiles.d/*.conf 2>/dev/null | tr '\n' ' ')"
echo; echo "== sysfs (read before lspci)"
for d in 0004:00:00.0 0004:01:00.0 0005:00:00.0 0005:01:00.0; do
  p=/sys/bus/pci/devices/$d
  printf '%s power_state=%s runtime=%s control=%s ' $d "$(cat $p/power_state 2>/dev/null)" "$(cat $p/power/runtime_status)" "$(cat $p/power/control)"
  for f in $p/link/l1*; do [ -e "$f" ] && printf '%s=%s ' "$(basename $f)" "$(cat $f)"; done; echo
done
echo; echo "== lspci"
for d in 0004:00:00.0 0004:01:00.0 0005:00:00.0 0005:01:00.0; do lspci -Dnnvv -s $d; echo; done
echo "== boot dmesg: 1bf0000 / 1b40000 / 0004: / ath12k / aspm"
dmesg | grep -iE '1bf0000|1b40000|0004:|ath12k|aspm'
