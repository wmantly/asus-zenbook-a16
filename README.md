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
| [`config/`](config/) | The live configs: tuning graph (`90-tuning.conf`), host config, systemd unit, WirePlumber rule, plus the AOP/dynamics variant stashes and the pre-Round-1 revert |
| [`docs/issues-and-fixes.md`](docs/issues-and-fixes.md) | What is applied on this UX3607OA besides the speaker graph: power, 60 Hz panel, webcam bridge, Mesa 26.1.6, lid suspend, GRUB default |
| [`config/apply-power-optimizations.sh`](config/apply-power-optimizations.sh) | schedutil, PCIe ASPM and runtime PM, 75/80 charge limit, sysctl, Wi-Fi power save |
| [`config/laptop-camera-bridge`](config/laptop-camera-bridge) | Republish `ov02c10` as NV12 so Chrome can open it. `config/libcamera/` is the libcamera 0.4.0 `Lut` tuning |
| [`docs/windows-soundgraph-dump.txt`](docs/windows-soundgraph-dump.txt) | Raw Windows AudioReach soundgraph dump (`pw-dump`-style, 703 lines) showing the injected SP/SP_VI modules — the evidence for the speaker-protection gap |

## Current state (2026-12-10)

- **Live chain**: app → `omarchy_speaker_tuning` virtual sink → Dolby speaker PEQ
  (dpe0..3) → AOP 20-band trim (**12A4 table — won A/B by ear over the "correct"
  16D4 table**) → 135 Hz HPF → 2 kHz LR4 crossover → per-driver EQ → lookahead
  limiters → 4-channel ALSA sink → hardware.
- **Round 1 applied (2026-12-10, listen #5 pending)**: woofer HPF relaxed from
  4th- to 2nd-order (`hp1` removed — Windows/DAX3 has no speaker HPF at all) and
  the limiter ceiling raised −1 → 0 dBFS (the s16 sink's hard max; Windows SAL
  clamps at +1.0/+0.7 dBFS). Target: the last two gaps vs Windows — *louder* and
  *more bass*. An ALSA-side probe ruled out the volume path (RX0/RX1/MIX/PA all
  at or near ceiling). Details: `docs/dolby-dax3-port.md` § "The louder/bass gap".
- **Stashed but inactive**: Dolby vlldp dynamics (MBC + REG limiter), validated
  value-exact against the 16D4 music block but neutral on the ear;
  `90-tuning.conf.pre-hpf` = the pre-Round-1 4th-order baseline (revert point).
- **Open**: Round 2 candidates (full-range `hp0` removal / REG reactivation /
  RX1 tweeter +4 dB / volume-leveler DRC), `filter_coefficients` blob semantics
  (12 kHz resonator bank), SP/SP_VI driver-level port (upstream series under review).

## Quick verify

```bash
pactl info | grep -i 'default sink'   # must be omarchy_speaker_tuning
systemctl --user status omarchy-speaker-tuning
wpctl status | sed -n '/Filters/,$p'  # chain nodes show under Filters
```