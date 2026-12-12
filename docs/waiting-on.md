# Waiting on: open threads, where to check, how to read the answers

Last updated: 2026-12-12. This is the hand-off list for anyone (or any new Claude session)
picking up the Zenbook A16 work. For each thread it says what we reported, what we're
waiting for, how to check, and what to do when something lands.

## Quick check

```sh
tools/check-updates.sh        # last 14 days; tools/check-updates.sh 30 for a month
```

It prints:
- **Local state:** kernel, BIOS, ASPM policy, which speaker tuning is installed.
- **Every FixItFoundry issue below,** with comments from that window.
- **FixItFoundry's recent commits and releases.**
- **lsp-plugins#689.**
- **The last linux-firmware changes for our Wi-Fi card.**

lore.kernel.org (kernel mailing lists) blocks scripted access behind a bot check, so the
script only prints links for those. Open them in a browser, and don't try to get around
the check.

Background for everything here: [`issues-and-fixes.md`](issues-and-fixes.md) (fix log).
Power measurements use [`tools/spel-meter.sh`](../tools/spel-meter.sh) (per-domain SoC
energy meters, root). The battery gauge (`power_now`) lags about 30 s and moves with
whatever Chrome is doing, so compare like with like, ideally alternating A/B.

## Machine facts a new session needs

- **Hardware:** ASUS Zenbook A16 UX3607OA, Snapdragon X2 Elite ("Glymur"), 70.6 Wh battery.
- **Firmware and kernel:** BIOS **314** (since 2026-12-11), FixItFoundry kernel
  **pkg16** (`7.3.6-ZenbookA16-20261209-final1-a16pkg16+`).
- **OS:** Debian 13, KDE Plasma 6.3 Wayland.
- **Battery goal:** at least 10 h of light use, so 7 W or less on average. Light use
  measured 4.9–5.7 W on 2026-12-12, and the OLED panel is about half of that
  (the SPEL meter labelled `wlan` is the panel rail, not Wi-Fi).
- **Root commands:** the owner runs them in their own terminal (sudo needs a TTY). Scripts
  that need root are written so they can be run with one `sudo` line.
- **Kernel provider:** FixItFoundry (https://github.com/FixItFoundry/zenbook-a16-linux)
  builds the kernel/DTB/firmware packages for this laptop. Fixes usually land there first
  as a new `pkgNN`.
- **Don't unload and reload the Wi-Fi driver** (`modprobe -r ath12k_wifi7`). After a failed
  firmware start it froze the machine (2026-12-12).

---

## Waiting on us

### FixItFoundry#24: mouse lag through USB-C docks (A/B test requested)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/24
- **Reported:** a Logi Bolt receiver on a USB-C dock gets 41 reports/s with 82 ms p95
  gaps while the dock's USB 3 Ethernet is busy. On the laptop's own USB-A port it gets
  120 reports/s with 8 ms gaps. Same with two different docks; not radio.
- **The maintainer asked (2026-12-11):** they're building pkg17 and want an A/B test of
  `snps,parkmode-disable-ss-quirk` on `usb@a600000` (Type-C port 0), without PSR, before
  putting it in the DTB. They also want the GUCTL1 bit 17 check, Hz/p99/max gap and
  Ethernet throughput, and confirmation that the lag returns on the normal boot. If SS
  doesn't help, try HS, or capture `usbmon` and xHCI trace events.
- **How to run it:** needs the dock, with the receiver plugged into the dock, and the
  dock on the port served by `a600000` (bus 3/4 in `lsusb -t`).
  1. `sudo tools/test-boot-setup.sh parkmode-ss`, then reboot. The test boot is one-time.
  2. `sudo tools/parkmode-check.sh`. Move the mouse in circles while it downloads.
  3. Reboot normally, then run `sudo tools/parkmode-check.sh` again for the stock numbers.
  4. If no change, repeat with `parkmode-hs`.
  5. Post both outputs on #24.
- **Reading the result:** GUCTL1 bit 17 = 1 confirms the quirk is active. A fix shows
  ~120 reports/s and a p99 under ~10 ms on the dock.

### FixItFoundry#19: Type-C USB controllers stay awake (question for us)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/19
- **Reported:** `a600000`/`a800000` (Type-C USB hosts) and their combo PHYs stay
  runtime-active with nothing plugged in.
- **The maintainer answered (2026-12-11):**
  - The PHYs (`fd5000`, `fde000`) staying active is **intentional** in pkg16 (patch 0227;
    suspending them broke cold-boot `dwc3` reset and display bring-up). Accept that.
  - The hosts suspend fine on their machine. They asked: do ours suspend after a fresh cold
    boot, before plugging anything in, and is `90-asus-zenbook-a16-power.rules` active? If
    not, send `power/autosuspend_delay_ms`, `power/runtime_error`, and
    `dmesg | grep -iE 'a600000|a800000|xhci|dwc3'`.
- **What we know (2026-12-12):** the rules file is installed. After a cold boot,
  `a800000` suspends. `a600000` / `xhci-hcd.4.auto` stays active (usage 0, root hubs
  suspended, `autosuspend_delay_ms` 200, no runtime error), possibly after something was
  plugged into port 0 earlier in that boot.
- **To answer:**
  1. Cold boot with nothing plugged into USB-C, then read
     `/sys/devices/platform/soc@0/a600000.usb/power/runtime_status` (and `a800000`) before
     plugging anything in.
  2. Plug in the charger or dock and unplug it, then read them again.
  3. Add `sudo dmesg | grep -iE 'a600000|a800000|xhci|dwc3'`.
  4. Reply on #19.

---

## Waiting on others

### FixItFoundry#25: battery floor (our Wi-Fi claim was wrong)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/25
- **Reported:** the SPEL `wlan` meter at 2.2–3.1 W and Wi-Fi L1.1/L1.2 never enabled.
- **Corrected (2026-12-12), after the maintainer's reply:** `wlan` (offset `0x4c`) is the
  OLED panel rail. It follows brightness and white/dark content (4.1 → 11.3 W on a white
  page going from 20% to 100%; Wi-Fi state barely moves it). With `powersupersave` set at
  boot, the Wi-Fi link does have L1.1/L1.2 and LTR. The earlier test had booted on
  `powersave`. Details: `issues-and-fixes.md`, section 1.
- **Waiting for:** the maintainer's take on the correction. Still open on their side: why
  a runtime switch to `powersupersave` enabled L1SS on the NVMe but not the Wi-Fi link,
  and a `default`-policy boot report they asked for (`sudo tools/pcie-l1ss-report.sh`;
  it needs a boot without our `tmpfiles.d` ASPM line).
- **Battery levers this leaves:** screen brightness and dark content. Re-measure with
  `tools/spel-brightness-ab.sh` if a kernel brings panel power features (PSR etc.).

### Newer Wi-Fi firmware for QCC2072
- **Where:** linux-firmware, `ath12k/QCC2072/hw1.0/` (the checker script lists the last
  changes). Debian ships it in `firmware-atheros`.
- **State (2026-12-12):** we run `WLAN.COL.1.0.c2-00277` (Sept 2024), which is still the
  newest upstream. Windows BSP 1.314 has `WLAN.COL.1.0-01922.1`, but it **does not work
  with ath12k** (tried 2026-12-12: no Wi-Fi, same power).
- **When a new version appears:** install it via the normal package, reboot (no driver
  reload) and check `sudo dmesg | grep fw_build_id`. (There is no Wi-Fi-only power meter;
  `wlan` in spel-meter is the panel.)

### pkg17 kernel from FixItFoundry
- **Where:** the FixItFoundry repo's commits and releases (checker script).
- **Expected:** possibly the DWC3 park-mode DTB fix (depends on our #24 test) and other
  fixes.
- **When it lands:** install it, rerun `sudo config/power/apply-power-optimizations.sh`,
  spot-check power with `tools/spel-meter.sh`, re-read their notes on
  `cluster_cl5` (patch 0205) and USB PM.

### FixItFoundry#18: speaker tuning packaged (done on their side)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/18
- **State:** they packaged our `config/audio/90-tuning.conf` (commit 5fdc56b) as
  `/etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf` in `zenbook-a16-support`,
  with credit in `UPSTREAM-CREDITS.md`. Their setup uses `suspend-timeout=2` instead of our
  always-awake plus Power Saver sleep service.
- **Watch for:** the package update arriving on this machine. The checker shows
  "FixItFoundry's ... not installed yet" until then. **When it arrives, don't run both:**
  ours (user service `omarchy-speaker-tuning` with
  `~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf`) plus theirs would apply
  the EQ twice. Pick one, then check the speakers sound the same as before.

### FixItFoundry#20: USB-C DisplayPort link training (someone else's report)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/20
- **Why we watch it:** it's the same Type-C DP path as our docks. We confirmed their port
  map, which corrected our #19.

### MST for docks with two outputs
- **Problem:** the BENFEI dock (dual HDMI) is an MST hub. The msm DP driver has no MST,
  so both screens mirror. The owner decided to wait for the fix rather than work around
  it.
- **Where:** kernel series "drm/msm/dp: Add MST support for MSM chipsets" (Yongxing Mou,
  v9, 2026-11-19, 29 patches; says Type-C MST was validated on Glymur). It depends on
  "drm: handle IRQ_HPD events correctly". FixItFoundry already carries patches 01 and 26.
- **Check:** in a browser, https://lore.kernel.org/all/?q=s%3A%22msm%2Fdp%22+s%3AMST, and
  FixItFoundry's commits for "MST".
- **When it lands:** plug in the dock with two screens and set them to extend in KDE
  display settings.

### Speaker protection v6 (Srinivas Kandagatla, AudioReach SP for WSA88xx)
- **Where:** linux-sound mailing list. The owner is on Cc of the v5 thread, so v6 should
  arrive by email. Background: [`sp-vi-speaker-protection.md`](sp-vi-speaker-protection.md).
- **Check:** in a browser, https://lore.kernel.org/all/?q=s%3A%22AudioReach+Active+speaker+protection%22
- **When v6 is posted:** test it on the A16 (or ask FixItFoundry to carry it) and reply on
  the thread with results. It would let the amps run without our `wsa-unlimit` workaround.

### lsp-plugins#689
- **Link:** https://github.com/lsp-plugins/lsp-plugins/issues/689 (no replies yet).
  Background is in [`dolby-dax3-port.md`](dolby-dax3-port.md). Adjust the tuning if they
  change the plugin's behavior.

### Panel self refresh (PSR)
- **State:** `msm.psr_enabled=1` makes the screen cut out (`frame done wait timed out`,
  "driver disabled vblank in self-refresh"). It's noted in #25; nothing is open upstream
  for it yet.
- **When FixItFoundry or upstream mentions eDP PSR fixes:** rerun the test. Put
  `OPTIONS="msm.psr_enabled=1"` in `/etc/default/zenbook-a16-test`, then `update-grub` and
  `grub-reboot zenbook-a16-test`.

### BIOS / Qualcomm BSP after 1.314
- **Where:** ASUS support page for the UX3607OA (Driver & Tools, then BIOS & Firmware).
  The update installs from Windows.
- **After an update:**
  - Check `cat /sys/class/dmi/id/bios_version` and that Wi-Fi comes up.
  - Check Secure Boot is still off and debian is first in the boot order.
  - BIOS 314 changed the Wi-Fi board ID; FixItFoundry handles that in its firmware script.

---

## Closed or decided (don't redo)

- **CPU clusters sleeping while awake** (`cluster_cl5` 9000 µs). No freeze on BIOS 314,
  but +0.5 W. Keep FixItFoundry's 1000 s workaround.
- **Windows-style CPU QoS split / core parking.** The CPU clusters are only ~0.5 W at light
  use, and EAS already keeps light work on the small cores.
- **Turning off Chrome features (QUIC, Gmail Chat) to save power.** The owner rejected
  this: fix the platform, not the apps.
- **Lower resolution.** No non-native modes exist, and the screen's fixed cost is small.
- **ASPM `powersupersave`.** Now the default (~0.2 W via NVMe L1.1/L1.2).
- **"Wi-Fi draws 3 W".** Wrong: the `wlan` meter is the OLED panel (2026-12-12).
- **Clock with seconds in Plasma.** Turned off; it kept plasmashell drawing at 60 fps.
