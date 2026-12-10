# ASUS Zenbook A16 (UX3607OA) — Linux Issues & Fixes Log

**Hardware / OS Baseline**
- **Laptop**: ASUS Zenbook A16 `UX3607OA` (Qualcomm Snapdragon X2 Elite / `qcom,glymur`, 18 cores, `aarch64`)
- **OS / Kernel**: Debian 13 (`trixie`), kernel `7.3.6-ZenbookA16-20261129-final1-a16pkg16+`
- **Desktop**: KDE Plasma on Wayland (`eDP-1` 2880×1800 OLED)
- **Upstream Bringup Repo**: https://github.com/FixItFoundry/zenbook-a16-linux (provides `/usr/share/zenbook-a16/` configs for `s2idle`, USB/SD runtime PM, devfreq polling, and UCM2 audio routing)

---

## 1. Power & Battery Optimization
- **Issue**: Brand-new install had idle draw ~6.58 W, legacy `ondemand` CPU governor, PCIe ASPM on `default`, PCIe endpoints (`0004:01:00.0` Wi-Fi, `0005:01:00.0` NVMe) pinned to `power/control=on`, Wi-Fi `power_save` forced off (`wifi.powersave = 2`), no battery charge limit (`0`/`0`), NMI watchdog enabled, and 120 Hz display refresh rate.
- **Why**: `power-profiles-daemon` uses `PlatformDriver: placeholder` on this platform so it doesn't tune governors/PCIe; Wi-Fi power save was disabled in `/etc/NetworkManager/conf.d/wifi-powersave-off.conf`.
- **Fix**: Created [`config/apply-power-optimizations.sh`](../config/apply-power-optimizations.sh) (with `--revert` support) to configure:
  - `schedutil` CPU governor on all 3 clusters (`policy0`, `policy6`, `policy12`) via `tmpfiles.d`
  - PCIe ASPM `powersave` via `tmpfiles.d`
  - Battery charge limits `75%` start / `80%` end on `qcom-battmgr-bat` via `tmpfiles.d`
  - PCIe runtime PM (`auto`) on `0004:01:00.0` and `0005:01:00.0` via `udev`
  - `kernel.nmi_watchdog = 0` and `vm.dirty_writeback_centisecs = 1500` via `sysctl.d`
  - `wifi.powersave = 3` in NetworkManager
  - Display: `kscreen-doctor output.eDP-1.mode.2` switches `eDP-1` from 120 Hz to 60 Hz on battery.
- **Status**: Applied. Governors are `schedutil`, charge limits are 75/80, ASPM policy is `powersave`, the PCIe runtime-PM rule and the sysctl file are installed. Wi-Fi power save is on via `/etc/NetworkManager/conf.d/zz-wifi-powersave-on.conf` (`wifi.powersave = 3`), which is read after `wifi-powersave-off.conf`. The panel is on `2880×1800@60`.
- **Note / Do Not Touch**: Keep `clk_ignore_unused pd_ignore_unused` in `/etc/default/grub` and `s2idle` in `/usr/share/zenbook-a16/glymur-s2idle.conf` unless upstream `zenbook-a16-linux` indicates otherwise.

---

## 2. Display: 1080p Equivalent & HDR Support
- **Issue 1 (Resolution)**: Wanted a 1080p-equivalent resolution (`1920x1200` on 16:10) for power savings.
  - **Why**: Panel EDID only exposes native `2880x1800` (at 120 Hz and 60 Hz). Desktop is already logically scaled to `1920x1200` (`Scale: 1.5`). On fixed-pixel eDP panels, lowering refresh rate (120 Hz → 60 Hz) saves far more power than forcing a scaled mode.
- **Issue 2 (HDR)**: `kscreen-doctor -o` reports `HDR: incapable` and `Wide Color Gamut: incapable`.
  - **Why**: The Qualcomm `msm` display driver on this kernel does not yet expose HDR/WCG DRM properties for `eDP-1`. OLED true blacks (`#000000` pixels off) still work in SDR (`sRGB`) mode, and dark mode saves OLED power.

---

## 3. Audio: Internal Speakers Quiet & Thin vs. Windows

- **Issue**: Internal speakers (`4× WSA8845`: woofers on `FL/FR`, tweeters on `RL/RR`) were quieter and thinner than on Windows. After the first tuning they were better, but short sounds started late and the path could go silent even with the volume slider up.

- **Why the hardware was already at the ceiling**: ALSA power-amp volumes are at max (`6/6`, `0.00 dB`). Codec digital gains are at the UCM ceiling (`WSA_RX0` 81 = −3 dB, `WSA_RX1` 77 = −7 dB, max 81). Turning those knobs further does not add level. Linux was also copying full-range stereo onto all four drivers, so the tweeters played bass they cannot reproduce and the woofers carried the whole band.

- **What Windows still does beyond this graph**: Windows on this machine (BIOS `UX3607OA.312`, Dolby Atmos DAX 3 tuning v115, subsystem `16D41043`) defaults the internal speakers to the music profile.
  - That music profile's static speaker EQ and audio-optimizer trim are the curves in the PipeWire graph. Its volume leveler, intelligent EQ, and dialog enhancer are off. Movie and Dynamic are the profiles that turn those on, and they react to the program as it plays. The XML stores the settings. The Dolby plugins were not disassembled or reimplemented.
  - The music profile does enable a multiband compressor and a regulator. Both were ported into a stashed graph (`90-tuning.conf.with-vlldp`) and listened to; neither won against the fixed curve.
  - `acdb_cal.acdb` on the speaker playback path is soft volume plus two safety limiters a little above full scale. It does not contain the woofer/tweeter split. Windows speaker protection (`SP` / `SP_VI`) is injected into the sound graph at runtime and limits temperature and excursion; it is not a tone curve, and this kernel does not have that driver series.

- **Fix (voicing)**: User PipeWire client `omarchy-speaker-tuning.service`, enabled on `default.target`.
  - `~/.config/pipewire/omarchy-speaker-tuning.conf` hosts the graph as its own PipeWire client, so a bad graph cannot stop `pipewire-pulse`.
  - `~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf` is the per-driver measurement for this UX3607OA (Shure MV7+, BIOS `UX3607OA.312`): 135 Hz LR4 high-pass on the woofers, 2 kHz LR4 crossover, woofer and tweeter correction, `+3.23 dB` (`g_in = 1.45`) into a stereo lookahead limiter per pair at −1 dBFS. An earlier transcription of the Dolby curve alone was quieter (`g_in = 0.8017`) and crossed over at 3 kHz on the woofers' breakup, so the measurement stayed as the crossover.
  - On 2026-12-09 two fixed curves from the owned Windows AUCD XML were placed in front of that crossover. The music-profile speaker PEQ (subsystem `16D41043`) is 1450 Hz `+4.0 dB`, 7900 Hz `−5.0 dB`, 495 Hz `−9.3 dB`, and 380 Hz `−4.0 dB`. The 2600 Hz band stays off, as it does in Dolby. After it, the audio-optimizer speaker trim from the original `12A4` table (`AUCD_DEV_0C29_SUBSYS_12A41043`): twenty bands, about `−0.5` to `+0.6 dB`. The `16D4` reswap of that trim (about `−1.1` to `+0.8 dB`) was tried and set aside as `90-tuning.conf.aop16d4`. These are the stored speaker EQ numbers, not a reimplementation of Dolby's leveler, dialog enhancer, or virtualizer. Listening against Windows: this stack mostly matches.
  - Playback is 4-channel `FL FR RL RR` into `alsa_output.platform-sound.HiFi__Speaker__sink`. The node apps should use is `omarchy_speaker_tuning` ("Laptop Speakers").
  - An earlier filter named `effect_input.zenbook_speakers_eq` was stored as the configured default and was not loaded, so sound fell through to the raw sink. That default was replaced.
  - EasyEffects was running with no preset and `process-all-outputs` true, so it sat on every output. That setting is now false and the empty service was stopped.

- **Fix (path, after the voicing was in place)**:
  - The raw endpoint is saved in `~/.local/state/wireplumber/default-routes` and had `mute: true`. **Laptop Speakers** feeds that endpoint, so a mute there silences the tuned path even when the slider looks up. It is unmuted and left at 100%. User volume belongs on **Laptop Speakers**. The slider had been at 140%, which only drives the limiter harder, so it was put back to the measured 100%.
  - `~/.config/wireplumber/wireplumber.conf.d/50-zenbook-speakers.conf` lowers the raw sink's priority, names it "Built-in Speakers (raw)", sets `session.suspend-timeout-seconds = 0`, and sets `resample.quality = 10`. The amps were suspending after about two seconds of silence, so the next sound started late while they woke. Quality 10 is the conversion into the 16-bit amplifiers.
  - The default source had been pointed at `omarchy_speaker_tuning` (the speaker monitor). It is `alsa_input.platform-sound.HiFi__Mic__source` again.
  - Chrome had a saved stream target of `easyeffects_sink` in `~/.local/state/wireplumber/stream-properties`. That sink no longer exists, so the target was removed. Restart Chrome if a tab is still silent.

- **Status**: Service enabled and restarted 2026-12-09 20:53 with the `12A4` stack. All four channels link. **Laptop Speakers** is the default sink, unmuted at 100%. Hardware digital gains were left at the UCM values this tuning was measured with. By ear this mostly matches Windows. What a fixed graph still cannot copy is the program-dependent Dolby processing and the Qualcomm speaker protection, described above.

---

## 4. Webcam: `ov02c10` / `hm1092` SoftwareISP Failing to Initialize
- **Issue**: Built-in webcam didn't work.
- **Why**: `wireplumber` logs showed `IPASoft: Algorithm 'Adjust' not found` -> `SoftwareIsp: IPA init failed` -> `Failed to create software ISP, disabling software debayering`. The `/usr/share/zenbook-a16/libcamera/ipa/simple/{ov02c10,hm1092}.yaml` tuning files use `Adjust:` (from newer libcamera), whereas Debian 13 ships `libcamera v0.4.0`, which uses `Lut:` instead.
- **Fix**:
  - Created user-local libcamera 0.4.0-compatible IPA configs at `~/.config/libcamera/ipa/simple/ov02c10.yaml` and `hm1092.yaml` using `Lut:` instead of `Adjust:`.
  - Set `LIBCAMERA_IPA_CONFIG_PATH=/home/william/.config/libcamera/ipa:/usr/share/libcamera/ipa` in `~/.config/environment.d/90-libcamera-ipa.conf` and the active systemd user environment, then restarted `pipewire` and `wireplumber`.
  - Verified `IPA init failed` and `disabling software debayering` errors are gone in `journalctl --user -u wireplumber`.
- **Chrome**: The PipeWire camera flag was already on. Chrome's process starts with `WebRtcPipeWireCamera`, so the flag is doing its job. PipeWire offers the `ov02c10` only as raw `RGBA`. Chrome's PipeWire camera path accepts `NV12`, `YUY2`, `I420`, and `UYVY`, and rejects `RGBA`, so the preview stays blank. Turning the flag off does not help on Wayland, because Chrome then has no other way to reach the camera. A second node, also named "Built-in Front Camera", is the IR sensor `hm1092` and offers no picture formats.
- **What was done**: `laptop-camera.service` (enabled on login) runs `~/.local/bin/laptop-camera-bridge`. It reads the front `ov02c10` at `/base/soc@0/cci@ac16000/i2c-bus@1/camera@36`, converts the frames to `NV12` 1280×720, and publishes a PipeWire camera named **LaptopCamera** (`node.name=laptop_camera`, `media.role=Camera`). That node is the default video source. The camera stays open while the service is running.
- **How to use it**: Reload the Chrome page that asks for the camera and choose **LaptopCamera**. Do not choose **Built-in Front Camera**. Those two entries are the raw sensor and the infrared camera, and Chrome still cannot use either of them.
- **What this does not fix**: The picture can still look green and washed out. The bridge only changes the format. libcamera 0.4.0 has no `ov02c10` gain helper (`IPASoft: Failed to create camera sensor helper for ov02c10`), so automatic exposure still clips and white balance goes green. The measured fix is libcamera 0.8.0 plus the pending `ov02c10` helper (black level 4096, linear gain 1/16). Debian does not ship that version.
- **Stop / start**: `systemctl --user stop laptop-camera.service` turns the bridge off. `systemctl --user start laptop-camera.service` turns it back on. It starts again at the next login.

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
- **Fix**: `~/.config/powerdevilrc` now suspends on lid close for AC and battery (`LidAction=1`). On battery it also suspends after 10 minutes with no input (`AutoSuspendAction=1`, `AutoSuspendIdleTimeoutSec=600`). Reloaded with `qdbus6 org.kde.Solid.PowerManagement reparseConfiguration`. Plugged-in idle still does not auto-suspend. The camera bridge was not running overnight. Speaker amps are kept awake between sounds; that costs power only while the system is awake, and it is not what produced the 2 W overnight line.
- **Status**: Config reloaded. Next close-the-lid or 10-minute idle on battery should enter `s2idle`. Confirm in the morning that the charge history has a gap instead of a point every half hour.

## 7. GRUB Default Kernel Selection
- **Issue**: GRUB defaults to `7.4.0-rc4+qcom-next-20261201-g7a535f841376` instead of the working `7.3.6-ZenbookA16-20261129-final1-a16pkg16+` kernel.
- **Why**: `/etc/default/grub.d/99-zenbook-a16-default.cfg` had `GRUB_DEFAULT` pointed at the `7.4.0-rc4+qcom-next-20261201-g7a535f841376` entry.
- **Fix**: `/etc/default/grub.d/99-zenbook-a16-default.cfg` sets `GRUB_DEFAULT` to `zenbook-a16-7.3.6-ZenbookA16-20261129-final1-a16pkg16+`, the working kernel with its device tree. The `7.4.0-rc4+qcom-next` entry is no longer the default.
