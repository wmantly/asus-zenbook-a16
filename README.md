# ASUS Zenbook A16 (UX3607OA) — notes & fixes

Reverse-engineering notes and a working speaker-tuning port for the ASUS Zenbook A16
on Linux: Snapdragon X Elite (Hamoa/X1E80100-class), 4× WSA8845 smart amps over
SoundWire, Arch Linux (Omarchy), PipeWire 1.4.2.

The Windows driver ships a host-side **Dolby DAX3 software APO** (`DolbyDax3Apo.dll`)
with per-subsystem tuning XMLs. Linux has no equivalent, so the tuning was ported into
the PipeWire graph as a filter-chain virtual sink (LSP Plugins LV2 nodes + PipeWire
builtins). Result: Dolby speaker PEQ + 20-band audio-optimizer trim + per-driver
crossover/EQ/limiters, A/B-verified by ear against the raw ALSA path.

## Contents

| Path | What |
|---|---|
| [`docs/dolby-dax3-port.md`](docs/dolby-dax3-port.md) | The full port: Windows source identification, ADSP analysis, chain architecture, every tuning table (Dolby PEQ, AOP, per-driver EQ, MBC/REG), listening verdicts, open items |
| [`docs/pipewire-tuning.md`](docs/pipewire-tuning.md) | Live setup & operations: file layout, systemd unit, A/B procedure, verification/recovery, and the hard-won gotchas (default-sink drift, registration delay, PortConfig, pw-dump quirks) |
| [`docs/sp-vi-speaker-protection.md`](docs/sp-vi-speaker-protection.md) | WSA884x SP/SP_VI speaker-protection status: the upstream v5 patch series, what it needs, and why Hamoa calibration was still broken at RFC time |
| [`config/`](config/) | The live configs: tuning graph (`90-tuning.conf`), host config, systemd unit, WirePlumber rule, amp-level hook, plus every variant stash and revert point |
| [`kmod/wsa-unlimit/`](kmod/wsa-unlimit/) | Kernel module raising the WSA amp digital-volume cap, udev rule, install/uninstall |
| [`tools/`](tools/) | Variant generators and the silent null-sink measurement harness |
| [`docs/issues-and-fixes.md`](docs/issues-and-fixes.md) | What is applied on this UX3607OA besides the speaker graph: power, 60 Hz panel, webcam bridge, Mesa 26.1.6, lid suspend, GRUB default |
| [`config/apply-power-optimizations.sh`](config/apply-power-optimizations.sh) | schedutil, PCIe ASPM and runtime PM, 75/80 charge limit, sysctl, Wi-Fi power save |
| [`config/laptop-camera-bridge`](config/laptop-camera-bridge) | Republish `ov02c10` as NV12 so Chrome can open it. `config/libcamera/` is the libcamera 0.4.0 `Lut` tuning |
| [`docs/windows-soundgraph-dump.txt`](docs/windows-soundgraph-dump.txt) | Raw Windows AudioReach soundgraph dump (`pw-dump`-style, 703 lines) showing the injected SP/SP_VI modules — the evidence for the speaker-protection gap |

## Current state (2026-12-10, Round 2)

**Round 2 found the main Windows gap: the DAX3 XML stores levels in 1/16 dB, not
0.01 dB** (noise gate `-1440` = −90 dB, leveler target `-320` = −20 dB, regulator
window `-192` = −12 dB — Dolby's DAP convention). The first port ran the AOP at
16 % strength and missed the `volmax-boost 96` (+6 dB). Details:
`docs/dolby-dax3-port.md` § "Round 2".

- **Live chain**: app → `omarchy_speaker_tuning` → Dolby speaker PEQ (dpe0..3) →
  AOP **16D4 at full strength + 6 dB volmax** → Dolby MBC (corrected units) →
  psychoacoustic bass (|x| harmonics, 150–450 Hz) → **bass-band limiter**
  (280 Hz LR4 split, −14 dB) → 135 Hz HPF → 2 kHz LR4 crossover → per-driver EQ →
  lookahead limiters (g_in +5 dB, 0 dBFS) → 4ch ALSA sink.
- **Amps above the stock cap**: `snd-soc-x1e80100` caps the WSA RX digital volume
  at 81 (−3 dB). [`kmod/wsa-unlimit`](kmod/wsa-unlimit/) raises the cap
  (`limit=87`); woofers run 87 (+3 dB), tweeters 83 (−1 dB). The bass limiter
  exists because 87 without it audibly distorted low bass. **No SP/SP_VI speaker
  protection is active — this trades a safety margin for loudness.**
- **Verdict (listen #8)**: "not perfect, but good enough" — roughly Windows-level,
  from ~3/4 before the amp step.
- **Revert points**: `90-tuning.conf.pre-units` (Round 1 chain),
  `kmod/wsa-unlimit/uninstall.sh` (stock cap + 81/77).
- **Open**: SP/SP_VI driver port (would make the amp headroom safe); Dolby
  regulator not ported (corrected, it cuts treble 4–8 dB on this machine);
  `filter_coefficients` blob semantics.

## Quick verify

```bash
pactl info | grep -i 'default sink'   # must be omarchy_speaker_tuning
systemctl --user status omarchy-speaker-tuning
wpctl status | sed -n '/Filters/,$p'  # chain nodes show under Filters
lsmod | grep wsa_unlimit              # amp cap raised
amixer -c 0 cget 'name=WSA WSA_RX0 Digital Volume' | tail -1   # 87
```