# Waiting on: open threads, where to check, how to read the answers

Last updated: 2026-12-12 (evening). This is the hand-off list for anyone (or any new Claude session)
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

Nothing open (2026-12-13). Offers still open if the maintainer takes them up:
- **#24:** an equal-load stock vs `parkmode-hs` repeat (`sudo RATE=30M tools/parkmode-check.sh`
  on each boot, dock hotplugged after login so the NIC is at 5000M), or a `usbmon` +
  `xhci-hcd` trace during a stall.
- **#19:** reboot trials for the port0 first-plug failure (dock unplugged at boot, plug in
  after login, note OK/dead), port1 comparison of the address-error glitch, full
  `tools/usb-c-state.sh` snapshots (in `~/asus/usbc-*.txt`).

---

## Waiting on others

### FixItFoundry#24: mouse lag through USB-C docks (A/B done, 2026-12-12)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/24
- **Posted results:** with the dock NIC at 5 Gb/s, stock 50 reports/s (p99 225 ms), SS
  park-mode quirk the same, HS quirk 93/s (p99 53 ms). With the NIC fallen back to USB 2,
  ~128/s (p99 15 ms) on any boot: the lag needs SuperSpeed traffic on the same controller.
- **Waiting for:** the maintainer's decision for pkg17 (HS quirk? deeper xHCI fix?).
- **Gotchas for tests:** bus numbers of `a600000` change between boots (3/4 or 5/6; the
  scripts find it by controller); plugging the dock in at boot puts the NIC on USB 2.

### FixItFoundry#19: Type-C USB (answered; new hotplug bug reported, 2026-12-12)
- **Link:** https://github.com/FixItFoundry/zenbook-a16-linux/issues/19
- **Posted:** both hosts suspend after a cold boot (the earlier "active" was after use).
  New: port0 sometimes never attaches USB on the first plug of a boot (DP works, only
  `dwc3-qcom a600000.usb: port-1 HS-PHY not in L2`); every port0 plug shows a failed first
  SuperSpeed address and one NIC drop + hub reset ~1.3 s later.
- **Workaround in place (2026-12-12):** the power script keeps port0's controller awake
  (~55 mW), so the first plug works. Waiting for: a proper wake on first plug in pkg17+;
  then drop `91-zenbook-a16-typec0-awake.rules`.

### Qualcomm's own kernel staging (qualcomm-linux/kernel-topics)
- **Where:** https://github.com/qualcomm-linux/kernel-topics. Branches `early/hwe/glymur`,
  `tech/all/dt/glymur`, `tech/bus/usb/all`, `tech/mm/drm`, `tech/net/ath`, `tech/pm/power`.
  Mostly `FROMLIST:` patches (posted upstream, not yet merged), which FixItFoundry can
  carry before mainline. `tools/check-updates.sh` lists new matching commits.
- **Leads found 2026-12-12, none in pkg16 (checked against its `patches/stable/series`):**
  - `c13c73b` eusb2-repeater: reset the repeater and program host CM.Lx at init. A device
    attached across boot never re-enumerates, and a too-short RPTR_OK poll can fail init.
    Port0's USB 2 PHY (`fd3000`) goes through an SMB2370 repeater (`pmic@9`), so this fits
    #19 (dead first plug, `HS-PHY not in L2`).
  - `2214e0e` eusb2-repeater: babble timer on SMB2370 Barrington V2. Without it, LS/FS
    devices behind it can lose the link (e.g. glitches when a charger is attached) and the
    port never recovers until replug. Fits #19, maybe #24 (full-speed receiver).
  - `30cbd55` qmp-combo: tune Glymur USB3 PLL bias (`CMN_IETRIM` 0x20 -> 0x0a) and PCS
    power state. Fits the failed first SuperSpeed address on every port0 plug.
  - `cabf647` (early/hwe/glymur) dwc3-qcom: reset the xHCI on resume on Glymur
    (devices lost after s2idle). `23c9537`: USB2 controller clock 120 -> 60 MHz.
- **Tested 2026-12-12: no effect on our dock bugs.** `c13c73b` + `2214e0e` (ported) and
  `30cbd55` built as pkg16 modules (source verified identical to pkg16 first; kept in
  `~/asus/qc-usb/` with `install.sh` / `--remove`). Both SMB2370s are Barrington V2 (rev
  0x04, babble timer active). Still: port0 first plug after boot dead, failed first SS
  address 6/6 + NIC bounce 5/6, mouse lag 52 reports/s p99 240 ms at 252 Mbit/s. Not worth
  carrying for us; `cabf647` (built-in dwc3-qcom) untested.
- **Confirmed cause of the first-plug failure:** port0 already reports data role "host"
  from boot, so the first plug brings no role change to wake the runtime-suspended
  controller, and connect-wake from the suspended PHY doesn't fire. Keeping
  `a600000.usb` + its `xhci-hcd.*` at `power/control=on` fixes it (now in the power script).

### zenbook-a16-dkms (FixItFoundry#26)

rafi67000/zenbook-a16-dkms is a copy of another A16 bring-up project for Ubuntu's kernel
(the author deleted their account). FixItFoundry#26 asks whether FixItFoundry will adopt it.
Its `docs/battery-life.md`, `docs/upstreaming.md` and the patches are the useful parts.
Compared with pkg16 on 2026-12-13:
- **Idle states (DT 0018): tested 2026-12-13, not adopted.** Works (CL4/SS1 accepted, no
  freeze), saved maybe 70 mW with video, within noise. Details in issues-and-fixes.md.
- **EAS: already active on pkg16.** An energy model for all 3 clusters (from `scmi-cpufreq`'s
  firmware powers), capacities 550/1024, `schedutil`. Theirs is measured with SPEL
  (`tools/em-calibrate`, cpufreq 0005), which would need their `qcom-pdp-cpufreq` driver.
- **Standby notifications** (ADSP sleepstate DT 0019 + energy 0002, PMIC glink lowlevel 0009,
  EC display-off asus-ec 0005/0006): aimed at suspend drain. Ours is already ~0.4 W, so this is
  low priority; it needs kernel module builds.
- **eDP link training** (msm 0017/0018): fixes the "flicker after the built-in panel is
  reconfigured" that FixItFoundry lists as open and #27 reports. The owner doesn't need it
  locally; FixItFoundry should pick it up.
- **GPU 2 MB alignment** (msm 0015): +10–14 % LLM tokens in their measurements; needs a rebuilt msm.
- Already in pkg16: the SMMU TLBIVAL fix (0135), SPEL, the ath12k/EC/camera pieces.
  Their 4.72 GHz comes from `qcom-pdp-cpufreq`; pkg16's scmi tops out at 4.45 GHz. Not a
  battery gain.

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

### pkg18 kernel from FixItFoundry (built 2026-12-17, not installed yet)
- **Released 2026-12-17:** Linux 7.3.9 + 244 patches. Fixes #19 (0308 dwc3-qcom root-hub wake on
  Type-C connect + 0284 QMP combo PLL bias/PCS tuning), EC exit-standby after s2idle (fans), RTC
  read + rtcwake, PCIe PHY thermal recalibration, schedutil/EAS by default, 17 stable backports.
  Support package: only tuned profiles changed (we don't use tuned).
- **Built locally:** `~/dev/a16-build/pkg18/bundle/debs/` (log `~/dev/a16-build/pkg18-build.log`,
  tree `a9a6c23fadd5` = FixItFoundry's verified tree). pkg17 was never made the default.
- **Install:**
  1. `sudo apt install ~/dev/a16-build/pkg18/bundle/debs/*.deb`
  2. The support upgrade relinks FixItFoundry's speaker tuning: `sudo rm /etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf`.
  3. Reboot, pick pkg18 by hand in GRUB.
  4. `kmod/wsa-unlimit/install.sh` (amp level back to 87), then `systemctl --user restart pipewire`.
     Check: `tools/check-updates.sh` local-state lines; mic-mute LED.
  5. #19 test: cold boot, first plug reversed, USB3 device, runtime PM left on `auto`; report on #19.
  6. If good: set `/etc/default/grub.d/99-zenbook-a16-default.cfg` and `/var/lib/zenbook-a16/rollback.json`
     both to `zenbook-a16-7.3.9-ZenbookA16-20261216-final1-a16pkg18+`, then `sudo update-grub`.

### pkg17 kernel from FixItFoundry (installed and booted 2026-12-15)
- **Released 2026-12-15:** Linux 7.3.8 + 215 patches. Has the HS park-mode quirk on both Type-C
  controllers (from our #24 A/B), eDP PHY v8 v2 (fixes the panel flicker), WCD9378 headset stack,
  ath12k MLO fixes; `cma=128M` dropped.
- **Built locally:** `~/dev/a16-build/pkg17/bundle/debs/` (log `~/dev/a16-build/pkg17-build.log`;
  `JOBS=4 PACKAGE_REVISION=17 BUILD_RPM=0 BUILD_DEB=1 kernel/stable/build.sh ~/dev/linux-stable ~/dev/a16-build/pkg17`).
- **Install:**
  1. `sudo apt install ~/dev/a16-build/pkg17/bundle/debs/*.deb` (all three together).
     Installed 2026-12-15. The first try failed in the kernel preinst: `/var/lib/zenbook-a16/rollback.json`
     still named the 11-29 pkg16 kernel while `/etc/default/grub.d/99-zenbook-a16-default.cfg`
     pinned the 12-09 one (we switched the default by hand). Fix: point rollback.json's `kernel`
     and `entry_id` at the 12-09 kernel, then rerun. Keep the two in step on future default changes.
  2. **Speakers, two fixes (found 2026-12-15 after the first pkg17 boot, "not as good as it used to"):**
     - The new `zenbook-a16-support` links our tuning system-wide
       (`/etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf`, a smart filter on the hardware
       speaker sink), so with `omarchy-speaker-tuning.service` running the chain applied twice
       (omarchy → zenbook_a16 → speaker). An empty same-name file in `~/.config/pipewire/pipewire.conf.d/`
       does **not** mask it. Fix: `sudo rm` the `/etc` link, then `systemctl --user restart pipewire`.
       `activate-hardware` recreates the link on every support-package upgrade, so repeat this each time.
       Check: `pw-link -l | grep zenbook_a16` prints nothing.
     - `wsa_unlimit` is built per kernel; on a new kernel the amps fall back to the stock cap 81
       (`zenbook-amp-levels` logs "wsa_unlimit cap not raised"). Fix: `kmod/wsa-unlimit/install.sh`
       after every kernel change. Check: `amixer -c 0 cget "name=WSA WSA_RX0 Digital Volume"` shows 87.
     Both done 2026-12-15; sound confirmed back to normal.
  3. Boot it by hand from GRUB first (install doesn't change the default), then make it the default.
  4. Rerun `sudo config/power/apply-power-optimizations.sh` (also installs the port0 keep-awake rule);
     spot-check power with `tools/spel-meter.sh`.
  5. pkg16 stays installed as the fallback.
- **Then:** the #24 `usbmon`/xhci trace (the HS quirk is now built in) and the #19 tests.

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
- **v6 posted 2026-12-16** (25 patches): https://ratatoskr.run/linux-sound/2026/12/18170000/t
  (lore mirror). Tested on T14s Gen 6/7 and the Glymur CRD (4x WSA8845, like ours); DTS patches
  for x1e78100-t14s, mahua-t14s and glymur-crd only, so the A16 needs its own DTS hunk.
  Earlier: v2 11-22, v3 11-30, v4 12-01, v5 12-04.
  **Decided 2026-12-16: wait** for the author's A16 SP topology (his A16 DTS patch exists; the
  topology on `audioreach-topology` has no SP yet). `tools/check-updates.sh` watches his linux,
  topology and UCM trees and flags when the A16 topology gains SP or an A16 UCM file appears.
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
- **Windows' idle states CL4 + SS1** (`test-boot-setup.sh idle-states`, 2026-12-13). Works,
  maybe −70 mW with video, within run-to-run noise. Not adopted; cluster 0 takes all IRQs, so
  the system domain never sleeps anyway.
- **Windows-style CPU QoS split / core parking.** The CPU clusters are only ~0.5 W at light
  use, and EAS already keeps light work on the small cores.
- **Turning off Chrome features (QUIC, Gmail Chat) to save power.** The owner rejected
  this: fix the platform, not the apps.
- **Lower resolution.** No non-native modes exist, and the screen's fixed cost is small.
- **ASPM `powersupersave`.** Now the default (~0.2 W via NVMe L1.1/L1.2).
- **"Wi-Fi draws 3 W".** Wrong: the `wlan` meter is the OLED panel (2026-12-12).
- **Clock with seconds in Plasma.** Turned off; it kept plasmashell drawing at 60 fps.
