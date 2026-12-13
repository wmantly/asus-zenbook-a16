# ASUS Zenbook A16 (UX3607OA) on Linux — speaker tuning & notes

Getting Windows-class sound out of the ASUS Zenbook A16 **UX3607OA** speakers on
Linux, plus the other fixes this machine needed. It builds on the hardware
bring-up from [FixItFoundry/zenbook-a16-linux](https://github.com/FixItFoundry/zenbook-a16-linux).

- **Hardware**: Snapdragon X2 Elite (`qcom,glymur`), 4× WSA8845 smart amps over
  SoundWire (woofer + tweeter per side)
- **Tested on**: Debian 13 (trixie), kernel 7.3.6 (FixItFoundry revision 16), PipeWire 1.6.9,
  WirePlumber 0.5.12, libcamera 0.7.1 (all three from trixie-backports), LSP Plugins 1.2.21

Windows ships a host-side **Dolby DAX3** audio processor with per-machine tuning
files. Linux has nothing equivalent, so this repo ports that tuning into a PipeWire
filter-chain, adds what the Windows audio stack provides elsewhere (dynamics,
bass handling, amp headroom), and documents how every number was derived.

> **Status (2026-12-10):** close to Windows by ear ("not perfect, but good
> enough"). It's a one-person research project. Corrections, measurements and
> "you're doing it wrong" are very welcome — see [How you can help](#how-you-can-help).

## The signal chain

```
apps → "Laptop Speakers" (omarchy_speaker_tuning, virtual sink)
     → Dolby speaker PEQ ─ Dolby audio-optimizer EQ (+6 dB volmax) ─ Dolby multiband compressor
     → psychoacoustic bass (harmonics of <150 Hz content, 150–450 Hz)
     → bass-band limiter (280 Hz split)  → 135 Hz high-pass
     → 2 kHz LR4 crossover ─┬─ woofers:  measured EQ → lookahead limiter
                            └─ tweeters: measured EQ → lookahead limiter
     → 4-channel ALSA sink (FL/FR woofers, RL/RR tweeters) → WSA8845 amps
```

## Install

Prerequisites:

- The A16 kernel and `zenbook-a16-support` packages from
  **[FixItFoundry/zenbook-a16-linux](https://github.com/FixItFoundry/zenbook-a16-linux)**,
  which does the hardware bring-up. Its UCM2 profile provides the 4-channel
  `HiFi__Speaker__sink` this chain feeds. (Omarchy: their `linux-omarchy` +
  `asus-zenbook-a16-support`.)
- PipeWire with `pipewire-pulse` (for `pactl`), WirePlumber, `alsa-utils`, and
  LSP Plugins LV2 (Debian: `lsp-plugins-lv2`).

```bash
git clone https://github.com/wmantly/asus-zenbook-a16
cd asus-zenbook-a16
config/audio/install.sh          # PipeWire chain, WirePlumber rule, systemd unit (no root)
pactl info | grep 'Default Sink' # → omarchy_speaker_tuning
```

The installer backs up anything it replaces. To try a variant, copy a file from
`config/audio/variants/` over `~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf`
and run `systemctl --user restart omarchy-speaker-tuning`.

### Optional: amp headroom (read this first)

The kernel caps the amps' digital volume at −3 dB because Linux has no speaker
protection (Windows has it: SP/SP_VI, which models voice-coil temperature and
excursion live). That cap is the last loudness gap to Windows.
[`kmod/wsa-unlimit`](kmod/wsa-unlimit/) is a tiny module that raises it; with it
the woofers run at +3 dB and the tweeters at −1 dB.

```bash
kmod/wsa-unlimit/install.sh      # builds for the running kernel; re-run after kernel updates
kmod/wsa-unlimit/uninstall.sh    # back to the stock cap
```

**This removes a safety margin, so use it at your own risk.** The software limiters
stop clipping and over-excursion on bass, but nothing models coil heating during
long, loud sessions. It's unsigned and taints the kernel. If the module isn't
loaded, the hook does nothing and you get the stock levels.

## Other fixes on this machine

| What | Where | State |
|---|---|---|
| **Webcam in Chrome** (on-demand PipeWire relay, sensor off when idle) | [`config/camera/`](config/camera/) | Works, meeting-grade quality |
| **Camera privacy key + LED** (powers the sensors off) | `config/camera/install.sh --privacy` | Works; bind the key once in KDE |
| **Mic-mute key LED** | [`config/leds/`](config/leds/) | Works |
| **Local LLM speed** (Ollama 5.9 → 22 tok/s; GPU not worth it yet) | [`docs/llm-performance.md`](docs/llm-performance.md) | Done |
| **Power profiles that work** (CPU clock caps per KDE profile; 8.8 → 6.8 W in the same browsing session) | [`config/power/`](config/power/) | Works |
| **Speakers sleep when silent in Power Saver** (about 1 W) | [`config/audio/zenbook-speaker-idle`](config/audio/zenbook-speaker-idle) | Works |
| **Per-domain power meter** (SoC energy counters: CPU clusters, GPU, memory, OLED panel...) | [`tools/spel-meter.sh`](tools/spel-meter.sh) | Works; showed the OLED panel is the biggest draw (the meter labelled `wlan` is the panel) |
| **Boot look**: Breeze GRUB and splash, short entry names | [`config/boot/boot-look.sh`](config/boot/boot-look.sh) | Works |
| **3-finger swipe up/down = Overview/Grid**, triggering after ~1 cm (KWin script) | [`config/desktop/install-three-finger-swipe.sh`](config/desktop/install-three-finger-swipe.sh) | Works |
| Kernel revision 16, boot options, GRUB, power, sleep | [`docs/issues-and-fixes.md`](docs/issues-and-fixes.md) | Sleep drain now about 0.4 W (was 2 W) |

> ⚠️ Don't load Debian 13's `v4l2loopback-dkms` 0.15.0 on kernel ≥ 6.18. It
> oopses on the first device query and, if it's loaded at boot, the machine won't
> boot. Details in [`config/camera/README.md`](config/camera/README.md).

## Repository layout

| Path | What |
|---|---|
| [`config/audio/`](config/audio/) | The live audio setup: graph (`90-tuning.conf`), host config, WirePlumber rule, systemd unit, amp hook, installer |
| [`config/audio/variants/`](config/audio/variants/) | Every A/B variant and revert point (see [its README](config/audio/variants/README.md)) |
| [`kmod/wsa-unlimit/`](kmod/wsa-unlimit/) | Amp-cap kernel module, udev rule, install/uninstall |
| [`tools/`](tools/) | Variant generators, a silent null-sink measurement harness, power meters and test-boot helpers |
| [`docs/dolby-dax3-port.md`](docs/dolby-dax3-port.md) | **The main write-up**: Windows source, the 1/16 dB units finding, every stage and table, measurements, listening log |
| [`docs/pipewire-tuning.md`](docs/pipewire-tuning.md) | Operating it: file layout, A/B procedure, verification, gotchas |
| [`docs/sp-vi-speaker-protection.md`](docs/sp-vi-speaker-protection.md) | Speaker protection (SP/SP_VI): upstream patch series status, what a port needs |
| [`docs/issues-and-fixes.md`](docs/issues-and-fixes.md) | Log of every fix: power, display, audio, webcam, GPU, sleep, GRUB, kernel, LEDs, LLM |
| [`docs/waiting-on.md`](docs/waiting-on.md) | **Open threads**: what we reported upstream, what we're waiting for, how to check (`tools/check-updates.sh`) and what to do when it lands |
| [`config/camera/`](config/camera/) | Webcam relay, libcamera 0.7 tuning, privacy switch, installer ([README](config/camera/README.md)) |
| [`config/leds/`](config/leds/) | Mic-mute key LED service |
| [`config/power/`](config/power/) | Power optimizations, including CPU clock caps per power profile |
| [`config/boot/`](config/boot/) | Breeze GRUB theme and splash, short GRUB entry names |
| [`config/desktop/`](config/desktop/) | KDE desktop tweaks: 3-finger Overview swipe (KWin script) |
| [`docs/llm-performance.md`](docs/llm-performance.md) | Ollama/llama.cpp benchmarks: threads, speculative draft, Vulkan |
| [`docs/windows-soundgraph-dump.txt`](docs/windows-soundgraph-dump.txt) | Raw Windows AudioReach graph dump — the evidence for the SP/SP_VI gap |

## Key findings

1. **The DAX3 XML stores levels in 1/16 dB, not 0.01 dB.** The XML itself proves it
   (noise gate `-1440` = −90 dB). Reading it wrong leaves the audio-optimizer EQ at
   16 % strength and drops a +6 dB boost. This probably applies to any
   Dolby-tuned laptop.
2. **The loudness ceiling is the amps' kernel volume cap, not the tuning.** On real
   music the woofer limiter already sits at 0 dBFS.
3. **LSP Plugins default traps in a fixed (headless) chain.** `mb_compressor`
   `envb` (sidechain tilt) and `mb_limiter` `gb` (gain boost) must both be 0.
   `mb_limiter` band thresholds didn't limit at all here
   ([lsp-plugins#689](https://github.com/lsp-plugins/lsp-plugins/issues/689)).

## How you can help

- **Same laptop?** Install it and report back. Is it close to Windows? Any
  distortion at high volume? Is your Dolby subsystem ID `16D41043` too (Windows:
  Device Manager → audio device → Hardware IDs)?
- **Speaker protection:** the upstream
  [SP/SP_VI series](https://lore.kernel.org/all/20261204113101.1141644-1-srinivas.kandagatla@oss.qualcomm.com/)
  is the proper fix for amp headroom. Testing it on Glymur retail hardware is the
  most valuable next step.
- **Measurements:** an acoustic sweep (Windows vs. Linux, same mic position)
  would replace the by-ear verdicts.
- **Dolby semantics:** the MBC time units, `band_group` field 6 and the
  `filter_coefficients` blob are still guesses. See the open items in the port doc.

Open an issue or a PR. A short note on how you checked something helps more
than a polished patch.

## Quick verify

```bash
pactl info | grep -i 'default sink'                       # omarchy_speaker_tuning
systemctl --user status omarchy-speaker-tuning
wpctl status | sed -n '/Filters/,$p'                      # chain nodes show under Filters
lsmod | grep wsa_unlimit                                  # only if you opted in
amixer -c 0 cget 'name=WSA WSA_RX0 Digital Volume' | tail -1   # 87 with the module, 81 without
```

## License

MIT ([LICENSE](LICENSE)); see [NOTICE](NOTICE) for the exceptions:
`kmod/wsa-unlimit/` is GPL-2.0-only.
Values derived from the vendor's Windows driver files are third-party material
included for interoperability research and are not covered by the license. Not
affiliated with ASUS, Dolby or Qualcomm.
