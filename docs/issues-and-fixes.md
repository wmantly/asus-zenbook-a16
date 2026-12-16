# ASUS Zenbook A16 (UX3607OA) — Linux Issues & Fixes Log

**Hardware / OS Baseline**
- **Laptop**: ASUS Zenbook A16 `UX3607OA` (Qualcomm Snapdragon X2 Elite / `qcom,glymur`, 18 cores, `aarch64`)
- **OS / Kernel**: Debian 13 (`trixie`), kernel `7.3.6-ZenbookA16-20261209-final1-a16pkg16+` (FixItFoundry revision 16), PipeWire 1.6.9 / WirePlumber 0.5.12 / libcamera 0.7.1 from `trixie-backports`
- **Desktop**: KDE Plasma on Wayland (`eDP-1` 2880×1800 OLED)
- **Upstream Bringup Repo**: https://github.com/FixItFoundry/zenbook-a16-linux (provides `/usr/share/zenbook-a16/` configs for `s2idle`, USB/SD runtime PM, devfreq polling, and UCM2 audio routing)

---

## 1. Power & Battery Optimization
- **Issue**: Brand-new install had idle draw ~6.58 W, legacy `ondemand` CPU governor, PCIe ASPM on `default`, PCIe endpoints (`0004:01:00.0` Wi-Fi, `0005:01:00.0` NVMe) pinned to `power/control=on`, Wi-Fi `power_save` forced off (`wifi.powersave = 2`), no battery charge limit (`0`/`0`), NMI watchdog enabled, and 120 Hz display refresh rate.
- **Why**: `power-profiles-daemon` uses `PlatformDriver: placeholder` on this platform so it doesn't tune governors/PCIe; Wi-Fi power save was disabled in `/etc/NetworkManager/conf.d/wifi-powersave-off.conf`.
- **Fix**: Created [`config/power/apply-power-optimizations.sh`](../config/power/apply-power-optimizations.sh) (with `--revert` support) to configure:
  - `schedutil` CPU governor on all 3 clusters (`policy0`, `policy6`, `policy12`) via `tmpfiles.d`
  - PCIe ASPM `powersupersave` (L1 plus L1.1/L1.2) via `tmpfiles.d`; it was `powersave` until 2026-12-12, see below
  - Battery charge limits `75%` start / `80%` end on `qcom-battmgr-bat` via `tmpfiles.d`
  - PCIe runtime PM (`auto`) on `0004:01:00.0` and `0005:01:00.0` via `udev`
  - `kernel.nmi_watchdog = 0` and `vm.dirty_writeback_centisecs = 1500` via `sysctl.d`
  - `wifi.powersave = 3` in NetworkManager
  - Display: `kscreen-doctor output.eDP-1.mode.2` switches `eDP-1` from 120 Hz to 60 Hz on battery.
- **Status**: Applied. Governors are `schedutil`, charge limits are 75/80, ASPM policy is `powersupersave`, the PCIe runtime-PM rule and the sysctl file are installed. Wi-Fi power save is on via `/etc/NetworkManager/conf.d/zz-wifi-powersave-on.conf` (`wifi.powersave = 3`), which is read after `wifi-powersave-off.conf`. The panel is on `2880×1800@60`.
- **CPU clocks follow the power profile (2026-12-10)**: `schedutil` runs the two big clusters (`policy6`, `policy12`) at either 0.88 GHz or the 4.45 GHz top, with almost nothing in between: about 30 min of a 2 h session at the top while the CPU was 96% idle. `power-profiles-daemon` can't help on its own: its only driver is `placeholder`, so Balanced and Power Saver behaved the same. [`config/power/zenbook-cpu-cap`](../config/power/zenbook-cpu-cap) now gives the KDE profile switch real effect:

  | Profile | Big clusters | `policy0` |
  |---|---|---|
  | Balanced on AC | 4.45 GHz (full) | 3.61 GHz (full) |
  | Balanced on battery | 3.03 GHz | 2.50 GHz |
  | Power Saver | 2.40 GHz | 2.07 GHz |

  - KDE Energy Saving is set to Balanced on AC and Power Saver on battery and low battery (`[Battery][Performance] PowerProfile=power-saver` in `powerdevilrc`).
  - A root service (`zenbook-cpu-cap --watch`) follows profile changes over D-Bus, and a udev rule follows the charger.
  - Fixed 2026-12-11: the service was `WantedBy=multi-user.target`, but `power-profiles-daemon` orders itself after `multi-user.target`. With our `After=power-profiles-daemon.service` that is a loop, so systemd silently dropped the service at every boot ("Job zenbook-cpu-cap.service/start deleted to break ordering cycle"). Only the charger rule set the caps. It is now `WantedBy=graphical.target`; rerun the script to move it.
  - `/etc/default/zenbook-cpu-cap` overrides the values. Measurement scripts create `/run/zenbook-cpu-cap.pause` to keep it from touching the clocks while they run.
  - Battery draw with the same Chrome tabs open: **8.8 W uncapped → 7.7 W Balanced on battery → 6.8 W Power Saver**.
- **Per-core power (2026-12-10)**: measured with [`tools/cpu-power-calibrate.sh`](../tools/cpu-power-calibrate.sh), 4 cores loaded per cluster on battery, corrected for the gauge's lag (time constant about 30 s, update every ~15 s):

  | Core | Speed | Power per core |
  |---|---|---|
  | Big | 1.38 GHz | ~0.36 W |
  | Big | 3.03 GHz | ~3.3 W |
  | Big | 4.45 GHz | ~10 W |
  | `policy0` | 1.21 GHz | ~0.19 W |
  | `policy0` | 2.50 GHz | ~0.73 W |
  | `policy0` | 3.61 GHz | ~1.8 W |

  - The top big-core speeds cost about 3× the power of 3 GHz for about 1.5× the speed; the clock caps cut exactly that.
  - Energy-aware scheduling is **already active**: the kernel registers an energy model for all three clusters (`/sys/kernel/debug/energy_model/cpu*`, µW, 4.8 GHz marked inefficient), even though the DT has no `dynamic-power-coefficient` and the OPPs carry 0 V.
  - Its relative costs match the measurements except at the big cores' top speeds. A replacement model loaded from a module was tried and dropped: nothing to gain.
- **Speaker path sleeps in Power Saver (2026-12-10)**: `50-zenbook-speakers.conf` keeps the speaker endpoint awake (`session.suspend-timeout-seconds = 0`) so sounds start on time. That keeps the ADSP, the WSA amps and the PipeWire DSP chain running in silence, which costs about **1 W**: 5.9 W awake vs 4.7 W suspended, same desktop load.
  - [`config/audio/zenbook-speaker-idle`](../config/audio/zenbook-speaker-idle) (user service) suspends the endpoint after 10 s of silence, but only in Power Saver. The next sound reopens it, and amp levels survive the suspend.
  - On AC (Balanced) the speakers stay always ready, as before.
- **Chrome Energy Saver (2026-12-10)**: Chrome 159 on Linux hides the Energy Saver ("battery saver") control in Settings → Performance, but the feature works. With Chrome fully quit, set `performance_tuning.battery_saver_mode.state` in `~/.config/google-chrome/Local State` to `2`, which means on when unplugged (0 off, 1 below 20%, 3 always). Chrome sees the battery: the leaf icon appears on battery. Memory Saver (`performance_tuning.high_efficiency_mode.state`) was already on.
  ```sh
  python3 -c 'import json;f="Local State";d=json.load(open(f));d.setdefault("performance_tuning",{}).setdefault("battery_saver_mode",{})["state"]=2;json.dump(d,open(f,"w"))'   # run in ~/.config/google-chrome with Chrome closed
  ```
- **Idle wakeups (2026-12-10, powertop)**: with Chrome closed, the system idles at about 590 wakeups/s and 7% CPU; cores sit 96–99% in idle states.
  - The webcam relay spawned `pw-link -l` every second. Each spawn woke PipeWire, WirePlumber, pipewire-pulse, the session bus and the portal, about 40 wakeups/s in total; the session bus alone went from 11/s to 0.1/s once it stopped.
  - The relay now follows links through one long-running `pw-dump -m`, so it only wakes on PipeWire changes. The black keep-alive frame stays at 1/s.
  - Still open, kernel side: the Type-C USB hosts (`a600000`, `a800000`; `xhci-hcd.4/5.auto` with usage 0, no active children, root hubs suspended) and their combo PHYs (`fd5000`, `fde000`) stay runtime-active with nothing plugged in. The internal-only USB host `a400000` suspends normally. Reported as [FixItFoundry#19](https://github.com/FixItFoundry/zenbook-a16-linux/issues/19).
    - The display controllers are fine. The Type-C ones (`af54000` DP0, `af5c000` DP1) suspend. `af64000` (HDMI, via `88e1000` and the `parade,ps185hdm` bridge) and `af6c000` (internal eDP panel) are the active ones, as expected. The first report mislabeled these; it was corrected on 2026-12-11.
    - The `DP_EXT_IRQ` lines in `/proc/interrupts` (~300/s) are not DisplayPort: they are `ath12k` Wi-Fi data-path MSIs from `0004:01:00.0`, i.e. ordinary network traffic.
- **Per-domain power meters (2026-12-12)**: the SoC's power limiter (`qcom-spel` powercap) has energy counters for each power domain. [`tools/spel-meter.sh`](../tools/spel-meter.sh) turns them into average mW per domain (root, read-only). Unlike the battery gauge there is no ~30 s lag, so short A/B tests work. A typical reading, Power Saver, Chrome open, dark desktop, screen at 20%:

  | Domain | Power |
  |---|---|
  | `sys` (whole system) | ~5.4 W |
  | `wlan` label, **really the OLED panel rail** (see below) | **2.4–2.8 W** |
  | `soc` (CPU, GPU, display/video, infrastructure, memory) | 0.9–1.3 W |
  | CPU clusters `cl0` + `cl1` + `cl2` | ~0.5 W together |
  | `infra` / `dram` / `igpu` / `mmcx` | 0.45–0.52 / 0.19–0.23 / 0.22 / 0.06 W |

- **The meter labelled `wlan` is the screen, not Wi-Fi (corrected 2026-12-12)**: the driver gives offset `0x4c` Qualcomm's generic name "wlan", and the DT says nothing about which rail it is. FixItFoundry pointed out that it tracks brightness; [`tools/spel-brightness-ab.sh`](../tools/spel-brightness-ab.sh) confirmed it here (on battery, brightness held through KDE, 3 pairs each):

  | Screen | `wlan` | `sys` | `soc` |
  |---|---|---|---|
  | Dark desktop, 20% | 2.4–2.8 W | 4.9–5.4 W | 0.9–1.2 W |
  | Dark desktop, 100% | 2.7–2.8 W | 5.5–5.6 W | 1.2 W |
  | White page, 20% | 4.1 W | 6.7–7.8 W | 1.2–1.8 W |
  | White page, 100% | **11.3 W** | **13.9 W** | 1.2 W |

  - So the OLED panel is the biggest consumer: about half the system on a dark desktop at 20%, and most of it on bright content. On an OLED only lit pixels cost power, so **dark themes and dark pages save more than anything else found so far** (a white page costs ~1.5 W more than a dark desktop at 20%; at 100% brightness the gap is ~8 W).
  - **Retracted:** "the Wi-Fi card draws 2.2–3.1 W" ([FixItFoundry#25](https://github.com/FixItFoundry/zenbook-a16-linux/issues/25)). That was this panel rail. Wi-Fi radio on/off/power-save barely moved it (3.1 / 3.0 / 3.1 W), which fits. The 0.9 W drop with the driver unloaded was an uncontrolled run (screen content may have changed). No meter covers the Wi-Fi card on its own.
  - **Also retracted:** "L1.1/L1.2 are never enabled for the Wi-Fi link". With `powersupersave` set at boot (as the power script does), both `0004:00:00.0` and `0004:01:00.0` have all four L1SS bits and LTR enabled. Our earlier test booted with `powersave` (which clears them) and switched policy at runtime.
  - Charging confuses this meter: on AC while charging it read 9–10 W and fell with the charge rate, so measure on battery.
  - Tried and failed: the Windows 1.314 Wi-Fi firmware (`WLAN.COL.1.0-01922.1`) packed into `firmware-2.bin`. ath12k loads it but Wi-Fi never comes up. **Don't unload and reload `ath12k_wifi7` after a failed firmware start: `modprobe -r` / `modprobe` froze the machine** (FixItFoundry: an ath12k error-path bug, fixed in 7.4 RC).
- **PCIe ASPM `powersupersave` (2026-12-12)**: it lets the NVMe link use L1.1/L1.2. Over 4 alternating 45 s pairs, `soc` dropped from 1094 to 899 mW on average (`infra` 476 → 401 mW), and the system total was lower in all 4 pairs. There were no NVMe or PCIe errors. It is now the default in the power script.
- **Clock with seconds keeps the GPU busy (2026-12-12)**: with "show seconds" on the Plasma digital clock, plasmashell rendered at the full 60 frames/s even with every window hidden and the panel auto-hidden. That is ~250 GPU and 60 display interrupts/s, plus 1,600–2,600 cross-CPU wakeups/s. With seconds off, an idle desktop has 0 redraws and 0 GPU interrupts, and the wakeups drop to ~300/s. KWin's Show Paint effect showed nothing, because the panel was hidden. Per-process GPU time in `/proc/<pid>/fdinfo` (`drm-engine-gpu`) pointed at plasmashell.
- **Screen cost (2026-12-12)**: at 10% brightness the screen-on draw equals screen-off within noise, so the panel's fixed cost (electronics plus scanout) is small, and brightness is the lever. The panel only offers 2880×1800 (60/120 Hz). Windows' 1920×1200 is a GPU-scaled mode that KDE 6.3 can't add, and by this measurement it wouldn't save much anyway.
- **Tried, no gain (2026-12-11/13)**:
  - **Windows' CPU idle states** (2026-12-13, `tools/test-boot-setup.sh idle-states`, measured with `tools/idle-state-ab.sh`). From zenbook-a16-dkms device-tree patch 0018: a light cluster state CL4 (PSCI `0x01000044`, 2.5 ms minimum residency) under CL5 (9 ms), and SS1 (`0x02000154`) for the system domain, with DRIPS kept out of runtime idle by a 1000 s minimum residency (v7.3 has no `system-state` property). The firmware accepts both new states (few rejections), and no freezes were seen in about 45 minutes; one boot came up with the usual panel flicker, cleared by closing and opening the lid, which can't be pinned on the test. Results, 10-minute runs on battery in power-saver (raw logs in [`data/`](data/), `idle-*-1213-*.txt`):

    | Load | Boot | SoC | Clusters (cl0+cl1+cl2) | dram | Whole system | Battery |
    |---|---|---|---|---|---|---|
    | desktop | normal (×2) | 1035, 1035 | 357, 308 | 145, 155 | 4539, 4674 | 4272, 4456 |
    | desktop | idle states | 1020 | 254 (cl2 at 3 mW) | 207 | 4709 | 4416 |
    | YouTube, muted | normal | 1080 | 397 | 197 | 4879 | 4674 |
    | YouTube, muted | idle states | 1002 | 334 | 259 | 4922 | 4541 |

    All mW. With video, SoC power was 78 mW lower and the clusters 63 mW lower, but single runs on the normal boot vary by up to 300 mW at the SoC, memory went up 62 mW, and whole-system and battery readings disagree. At best about 1.5 % of total draw, not worth a custom device tree on every kernel. The CL5 penalty of 2026-12-11 is gone with CL4 in place: the governor now uses CL4 for short gaps. Cluster 0 still can't benefit: it takes all interrupts and 70–100 % of its sleeps end early, so the system domain never reaches SS1 or DRIPS. Worth retrying if interrupts get spread across clusters, or with a repeat pair of runs if anyone wants a firmer number.
  - **CPU clusters sleeping while awake** (`cluster_cl5` `min-residency-us` 9000 instead of FixItFoundry's 1000 s, `tools/test-boot-setup.sh cluster-idle`). On BIOS 314 there was no freeze in about 20 min, but it drew **0.5 W more** (7.21 vs 6.74 W, same conditions). Clusters were woken early in 58–100% of entries, and the system domain never collapsed because cluster 0 takes all IRQs.
  - **Panel self refresh** (`msm.psr_enabled=1`): the screen kept cutting out, with `frame done wait timed out` errors and a `driver disabled vblank in self-refresh` warning in `dmesg`. Not usable yet.
  - **Windows-style CPU QoS split or core parking**: the clusters total ~0.5 W at light use, and energy-aware scheduling already keeps light work on the 6 small cores at ~1 GHz (small cores ~4% busy, big cores <1%).
  - **Camera relay and speaker services**: ≤0.1 W each.
- **Boot options**: `clk_ignore_unused pd_ignore_unused` were removed from `/etc/kernel/cmdline` (which the A16 GRUB entries use) and `/etc/default/grub` on 2026-12-10. FixItFoundry dropped them in revision 14 and measured full `s2idle` collapse without them. Keep `s2idle` in `/usr/share/zenbook-a16/glymur-s2idle.conf`.

---

## 2. Display: 1080p Equivalent & HDR Support
- **Issue 1 (Resolution)**: Wanted a 1080p-equivalent resolution (`1920x1200` on 16:10) for power savings.
  - **Why**: Panel EDID only exposes native `2880x1800` (at 120 Hz and 60 Hz). Desktop is already logically scaled to `1920x1200` (`Scale: 1.5`). On fixed-pixel eDP panels, lowering refresh rate (120 Hz → 60 Hz) saves far more power than forcing a scaled mode.
- **Issue 2 (HDR)**: `kscreen-doctor -o` reports `HDR: incapable` and `Wide Color Gamut: incapable`.
  - **Why**: The Qualcomm `msm` display driver on this kernel does not yet expose HDR/WCG DRM properties for `eDP-1`. OLED true blacks (`#000000` pixels off) still work in SDR (`sRGB`) mode, and dark mode saves OLED power.

---

## 3. Audio: Internal Speakers Quiet & Thin vs. Windows

- **Issue**: The internal speakers (4× WSA8845: woofers on `FL/FR`, tweeters on
  `RL/RR`) were much quieter and thinner than on Windows.
- **Fix**: A PipeWire filter-chain that ports the Windows Dolby DAX3 tuning
  (subsystem `16D41043`, music profile) and adds a crossover, per-driver EQ,
  dynamics, psychoacoustic bass and limiters, plus an optional module that
  raises the kernel's −3 dB amp cap. Install with `config/audio/install.sh`; see
  the [README](../README.md) and the full write-up in
  [`docs/dolby-dax3-port.md`](dolby-dax3-port.md).
- **Path pitfalls hit along the way** (still worth checking if sound goes quiet
  or silent):
  - A saved `mute: true` on the raw speaker endpoint in
    `~/.local/state/wireplumber/default-routes` silences the tuned path even
    with the slider up. Keep the raw sink unmuted at 100% and control volume
    on **Laptop Speakers**.
  - Stale saved targets (for example `easyeffects_sink` in
    `~/.local/state/wireplumber/stream-properties`) send apps to a sink that no
    longer exists. Remove them and restart the app.
  - EasyEffects with `process-all-outputs` true sits on every output; turn it off.
  - The amps suspended after ~2 s of silence, so the next sound started late.
    `50-zenbook-speakers.conf` sets `session.suspend-timeout-seconds = 0`.
- **Status (2026-12-10)**: close to Windows by ear. The remaining gap is speaker
  protection (SP/SP_VI), see [`sp-vi-speaker-protection.md`](sp-vi-speaker-protection.md).

---

## 4. Webcam: no picture, then nothing in Chrome
- **Issue**: The built-in webcam didn't work, and later Chrome reported *NotFoundError: Requested device not found*.
- **Why**: Several layers, each hiding the next (details in [`config/camera/README.md`](../config/camera/README.md)):
  - Debian 13's libcamera 0.4 can't debayer the OV02C10's 10-bit packed format (`Unsupported input format R10_CSI2P`).
  - After upgrading to libcamera 0.7.1, the old 0.4-era tuning files in `~/.config/libcamera/ipa/simple/` used a `Lut` algorithm that 0.7 rejects (`IPA init failed`).
  - libcamera outputs only RGB. Debian's PipeWire has only a dummy video converter, and Chrome 159 only handles YUY2 from a stream-provided node: NV12 and I420 crash its video capture service.
  - WirePlumber 0.5.12 can't link a video node that lacks `media.type`. This is also why the old `laptop-camera-bridge` never worked.
  - The desktop portal's permission store had `devices/camera` = `no` for host apps, so Chrome's `AccessCamera` call was silently refused.
- **Fix**:
  - `trixie-backports`: libcamera 0.7.1, PipeWire 1.6.9, WirePlumber 0.5.12, plus FixItFoundry's 0.7 tuning files.
  - [`config/camera/zenbook-camera-relay`](../config/camera/zenbook-camera-relay): an on-demand PipeWire camera **"Laptop Camera"** (YUY2 1280×720@30). The sensor powers up only while an app uses it, with the white LED by the lens on. Raw libcamera nodes are hidden. The portal permission is set to `yes`.
  - Install: `config/camera/install.sh`, and enable `chrome://flags/#enable-webrtc-pipewire-camera`.
- **Status**: Working in Chrome at 30 fps; the sensor is suspended when idle. The old bridge was removed.
- **Quality**: Awful but workable for meetings. It's a 2 MP raw sensor run through libcamera's software ISP with only black-level tuning: soft, noisy, flat colour, and dim in low light. Windows uses Qualcomm's hardware ISP with full tuning. Better results would need a calibrated tuning file (CCM, lens shading) or the pending upstream `ov02c10` sensor helper.
- **Warning**: Do not use Debian's `v4l2loopback-dkms` 0.15.0 on kernel ≥ 6.18. It oopses in `vidioc_querycap` as soon as udev probes the device, and with it in `/etc/modules-load.d` the machine wouldn't boot (recovered from a live USB, 2026-12-10). Fixed upstream in 0.15.3.

---

## 5. GPU Acceleration & Minecraft Java Edition
- **Issue 1 (Official Minecraft Launcher)**: `plasma-discover` failed to install `minecraft-launcher` with unmet dependencies.
  - **Why**: Mojang's official `.deb` is `amd64` (x86_64) only, whereas this laptop is `arm64` (`aarch64`).
  - **Fix**: Use **Prism Launcher** (`prismlauncher` `11.0.2-1~bpo13+1` in apt) + native `arm64` **`openjdk-21-jre`** (`sudo apt install prismlauncher openjdk-21-jre`), which natively supports `arm64` Minecraft and LWJGL.
- **Issue 2 (GPU falling back to `llvmpipe` software rendering)**:
  - **Why**: `/dev/dri/renderD128` is present, but Debian 13's Mesa `25.0.7` reports `TU: error: device (chip_id = 18444070041, gpu_id = 0) is unsupported (VK_ERROR_INCOMPATIBLE_DRIVER)` for Snapdragon X2 Elite's Adreno GPU, causing OpenGL and Vulkan to fall back to `llvmpipe`.
  - **Impact**: Minecraft Java will launch and run on the 18 CPU cores, but FPS and battery life will be limited until Mesa is upgraded.
  - **Fix**: `trixie-backports` Mesa `26.1.6-1~bpo13+1` is installed (`mesa-vulkan-drivers` and the matching GL/EGL/VA packages).

---

## 6. Sleep: ~2 W all night, about 40% by morning

- **Issue**: Battery fell about 40% overnight. From 22:00 at 70% to 08:40 at 29% is 41 points. UPower recorded a discharge every 26–31 minutes straight through 00:00–08:00, about 2.0 W. A real suspend would have left a multi-hour gap in that history.
- **Why**: The machine never suspended. This boot has had short suspends (`/sys/power/suspend_stats/success` is nonzero) but nothing that stayed down. On battery, PowerDevil turns the panel off after 2 minutes (`TurnOffDisplayIdleTimeoutSec=120`) and `AutoSuspendAction=0`, so idle stops at a dark screen. The lid switch exists (`gpio-keys`, `SW_LID`, PowerDevil `isLidPresent=true`) but `[AC] LidAction=0` means closing the lid on AC does nothing, and battery had no lid action and no idle suspend.
- **Fix**: `~/.config/powerdevilrc` now suspends on lid close for AC and battery (`LidAction=1`). On battery it also suspends after 10 minutes with no input (`AutoSuspendAction=1`, `AutoSuspendIdleTimeoutSec=600`). Reloaded with `qdbus6 org.kde.Solid.PowerManagement reparseConfiguration`. Plugged-in idle still does not auto-suspend. The camera bridge was not running overnight. Speaker amps are kept awake between sounds (about 1 W while awake, see section 1; now released in Power Saver); that is not what produced the 2 W overnight line.
- **Status**: Config reloaded. Next close-the-lid or 10-minute idle on battery should enter `s2idle`. Confirm in the morning that the charge history has a gap instead of a point every half hour.

## 7. GRUB Default Kernel Selection
- **Where the default lives**: `/etc/default/grub.d/99-zenbook-a16-default.cfg` sets `GRUB_DEFAULT`, and it overrides `/etc/default/grub`. Editing only `/etc/default/grub` changes nothing.
- **History**: The default once pointed at an unbootable `7.4.0-rc4+qcom-next-20261201` entry. It was moved to `zenbook-a16-7.3.6-ZenbookA16-20261129-final1-a16pkg16+`.
- **Current (2026-12-10)**: The revision 16 kernel was first booted once with `grub-reboot zenbook-a16-7.3.6-ZenbookA16-20261209-final1-a16pkg16+`, with the 20261129 kernel kept as a fallback. To make it the default:
  ```
  sudo sed -i 's/20261129-final1/20261209-final1/' /etc/default/grub.d/99-zenbook-a16-default.cfg && sudo update-grub
  ```
- **Boot look (2026-12-10)**: [`config/boot/boot-look.sh`](../config/boot/boot-look.sh) installs the Breeze GRUB theme with a larger font mode (`GRUB_GFXMODE=1280x800,…`) and the Breeze Plymouth splash. It adds `splash` to `/etc/kernel/cmdline`, points `GRUB_DEFAULT` at the newest A16 kernel and rebuilds the initramfs.
  - It also installs [`06_zenbook_a16_short`](../config/boot/06_zenbook_a16_short), which runs FixItFoundry's generator and renames entries to `Linux 7.3.6 (2026-12-09)`, newest first and above Windows. The entry ids are unchanged, so `GRUB_DEFAULT` and FixItFoundry's tools still match.
  - `dpkg-statoverride` sets `41_zenbook_a16` (now duplicated by the new hook), `10_linux` and `20_linux_xen` to 0644. Debian's own entries have no DTB and can't boot this machine.
  - `GRUB_BACKGROUND=""` removes Debian's wallpaper from the "Booting …" text screen GRUB shows after an entry is picked. That screen can't be turned off, but it is now plain black.

- **Re-measured (2026-12-11)**: on revision 16 without `clk_ignore_unused pd_ignore_unused`, lid closed at 23:01 at 44% (31.47 Wh) and opened at 08:41 at 39% (27.63 Wh). That is 3.8 Wh in 9 h 40 min, an average of **about 0.4 W** including the minutes awake around lid close and open, down from about 2 W. `suspend_stats` shows one successful suspend and no failures (`s2idle`). A full battery now lasts about a week asleep.

---

## 8. Kernel update to FixItFoundry revision 16 (2026-12-10)
- **Why**: The local "pkg16" kernel was built on 2026-12-07 from the revision 15 tree. FixItFoundry's official revision 16 (181 patches, tree `a1e121e18233`) added the SoundWire clock-stop wait, the qmp-combo runtime-resume deadlock fix, hid-asus keyboard backlight off in `s2idle`, GMU sync_state v2, the Glymur DisplayPort PHY v7 series, eDP link-training retry v2, and an MHI NULL guard.
- **How**: Shallow clone `v7.3.6` stable (`1a0388846138`), then `JOBS=12 BUILD_RPM=0 BUILD_DEB=1 kernel/stable/build.sh ~/dev/linux-stable ~/dev/a16-build/pkg16` from their repo. It builds `linux-image`, `zenbook-a16-support` and `zenbook-a16-kernel` DEBs, and writes nothing outside the output directory. Install all three together with `apt install ./*.deb`. The amp module ([`kmod/wsa-unlimit`](../kmod/wsa-unlimit/)) can be built for the new kernel before booting it: `make -C <bundle>/lib/modules/<release>/build M=$PWD modules`.
- **Firmware**: FixItFoundry's `iso/glymur-fetch-firmware.sh --check` passes all 13 checks (A16 Wi-Fi board data through `board.bin`, current topology layout).
- **Status**: Booted cleanly with no failed units. The only taint is the out-of-tree `wsa_unlimit`. Amps came up at 87/83, and camera and audio work.

---

## 9. Keyboard lights: mic-mute and camera keys
- **Issue**: Neither key's LED did anything.
- **Why**: The LEDs exist as GPIO LEDs (mic mute: `orange:micmute`, renamed `platform::micmute` in pkg17; camera: `orange:indicator`), but the kernel's `audio-micmute` trigger needs `CONFIG_LEDS_TRIGGER_AUDIO`, which the A16 config leaves off. Nothing drove the camera LED. The camera key itself works (`KEY_CAMERA`, which reaches KDE as `XF86WebCam`).
- **Fix**:
  - Mic mute: [`config/leds/zenbook-micmute-led`](../config/leds/zenbook-micmute-led), a user service that follows the default source's mute state through `pactl subscribe`. Install with `config/leds/install.sh`; it also installs `98-zenbook-micmute.rules`, giving the `video` group write access under either LED name (the support package's `99-glymur-leds.rules` only covers the old name, and our own file survives package upgrades).
  - Camera: `config/camera/install.sh --privacy` installs a root helper (narrow sudoers rule for the `video` group) that unbinds or rebinds the OV02C10/HM1092 drivers and sets the orange LED, plus a KDE launcher. Bind the key once in System Settings → Keyboard → Shortcuts. Writing `_launch=Camera` into `kglobalshortcutsrc` doesn't work: KDE blanks it at login.
- **Status**: Mic-mute LED working (rechecked on pkg17 2026-12-15 after the rename). Camera switch tested both ways; the camera comes back cleanly after `on`.

---

## 10. Local LLM speed
- **Issue**: Ollama was slow (about 6 tok/s on a 26B IQ4_NL model).
- **Why / Fix**: Ollama defaulted to 18 threads, and generation collapses past 12 on this chip. The model's speculative draft also halved the speed. A Modelfile with `num_thread 12` and `draft_num_predict 0` brings it to **22–23 tok/s**. The Adreno GPU (Vulkan/turnip) is 5× slower at generation for now. Full numbers: [`docs/llm-performance.md`](llm-performance.md).

---

## 11. External displays: MST docks mirror instead of extending (known, fix in progress)
- **Issue**: A BENFEI 11-in-1 USB-C dock (dual HDMI + VGA) shows the same picture on both HDMI monitors. The same dock extends normally on an Intel/AMD Linux laptop.
- **Why**: The dock is an MST hub (sink DPCD rev 1.2, `MSTM_CAP` = 1, read through `/dev/drm_dp_aux1`). The `msm` DP driver in revision 16 has no MST support, so the laptop sends one stream (`DP-2`, DP alt mode on Type-C port1) and the dock copies it to every output.
- **Upstream**: Qualcomm's "drm/msm/dp: Add MST support for MSM chipsets" (v9, 2026-11-19, 29 patches) says "Type-C MST has been validated on Glymur with MST dongles". It depends on Dmitry Baryshkov's "drm: handle IRQ_HPD events correctly". Under review, not merged as of 2026-12-11. FixItFoundry already carries two of its patches.
- **Workaround**: one monitor on the laptop's own HDMI port and one on the dock gives two independent external screens.
- **Related: wireless mouse lags on the dock (2026-12-11)**: a Logi Bolt receiver on a USB-C dock hub, with USB gigabit Ethernet on the same dock, loses most of its reports. Two docks were tried (Realtek RTL8153 and ASIX AX88179 Ethernet); the second was worse. Measured with [`tools/mouse-latency.py`](../tools/mouse-latency.py) (15 s of circles):

  | Receiver on | Reports/s | p95 gap | p99 gap | Gaps > 25 ms |
  |---|---|---|---|---|
  | Dock | 41 | 82 ms | 187 ms | 123 |
  | Laptop's own USB-A port | 120 | 8.0 ms | 8.1 ms | 5 |

  - **Workaround**: plug the receiver into the laptop. The cause is on the laptop side: the Type-C USB controller loses full-speed reports behind the dock hub while the 5 Gb/s side is busy. Not radio: still lags with the receiver on an extension cable. Reported as [FixItFoundry#24](https://github.com/FixItFoundry/zenbook-a16-linux/issues/24),. Park-mode A/B (2026-12-12, dock NIC at 5 Gb/s): stock 50 reports/s (p99 225 ms), `snps,parkmode-disable-ss-quirk` the same, `snps,parkmode-disable-hs-quirk` 93/s (p99 53 ms), so HS helps partly. With the NIC on USB 2 instead, the mouse is fine (~128/s, p99 15 ms) even at 250 Mbit/s: the lag needs SuperSpeed traffic on the same controller. Tools: `tools/test-boot-setup.sh parkmode-ss|parkmode-hs`, `tools/parkmode-check.sh` (with `RATE=30M` for equal load).
  - **Port0 hotplug (2026-12-12)**: plugging the dock in at boot puts its NIC on USB 2 (the dock's USB 3 hub enumerates ~1.6 s late), so hotplug it after login. The first plug of a boot gets no USB on port0 (display works; only `HS-PHY not in L2` in `dmesg`; 3 of 3 first plugs). Cause: the runtime-suspended controller isn't woken, because port0 already reports data role "host" from boot. **Fix (2026-12-12): the power script keeps `a600000.usb` and its `xhci-hcd` runtime-active** (`91-zenbook-a16-typec0-awake.rules`, ~55 mW); first plug then works. Qualcomm's eUSB2-repeater/QMP patches did not help (see `waiting-on.md`). Every port0 plug logs a failed first SuperSpeed address and one NIC drop/hub reset. Reported on [FixItFoundry#19](https://github.com/FixItFoundry/zenbook-a16-linux/issues/19); tools `tools/usb-c-state.sh`, `tools/usb-c-plug-trial.sh`.
  - **Side note**: `firmware-realtek` was missing, so the RTL8153 ran without its `rtl8153a-3.fw` patch. Installing it did not change the lag.

