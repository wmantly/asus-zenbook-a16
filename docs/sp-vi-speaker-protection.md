# WSA884x SP/SP_VI speaker protection — upstream status

The remaining Windows-vs-Linux gap after the Dolby port: ADSP-side **speaker
protection**. Researched 2026-12-09.

## Background

ACDB analysis showed the Linux ADSP speaker path carries only soft volume +
~1 dB safety limiters. But the Windows graph dump (`out3.txt`, 703 lines) has
**SP** (`0x70010e2`) and **SP_VI** (`0x70010e3`) modules living *only* in the
global soundgraph `0xb0000001` — Windows injects them at runtime from the
driver/topology. They are not in any ACDB or tuning XML.

- **SP_VI** = voice-interface feedback module: the WSA amp's **V/I sense
  capture ports** (VISENSE, upstream kcontrol `VISENSE Switch` in
  `sound/soc/codecs/wsa884x.c`) powered up as 8 kHz/32-bit capture (one V/I
  pair per speaker) during playback. V/I data never reaches userspace — the
  capture DAIs feed the DSP directly.
- **SP** = ADSP speaker protection: uses live V/I feedback to keep each
  speaker within **temperature and excursion limits** (DSP-side voice-coil
  model, complementing the WSA's internal protection).

## The upstream series

**`[PATCH v5 00/24] ASoC: qcom: AudioReach Active speaker protection for WSA88xx`**

- Authors: Srinivas Kandagatla (13 patches) + Ravi Hothi (11), Qualcomm OSS
- **v5: 2026-12-04**, under review (Mark Brown replied on 14/24 on 2026-12-09;
  Krzysztof Kozlowski reviewed 05/24). History: RFC v1 2026-10-23 (23 patches)
  → v2 2026-11-22 → v3 late Nov → v4 2026-12-01 → v5.
- lore: `20261204113101.1141644-1-srinivas.kandagatla@oss.qualcomm.com`
- Kernel-only: 23 files, +2163/−143 (`audioreach.c` +819, `topology.c` +313,
  `sdw.c` +237, `wsa884x.c` +165, new multi-direction-codec docs). No firmware
  blobs in the series.
- Mechanism: SP module in the playback graph + SP_VI in a VI-feedback graph,
  joined by a codec-to-codec **control link**. One-time cold calibration
  (speakers cold): DSP makes its own stimulus, SP_VI measures each speaker's
  **R0** (voice-coil resistance), driver records **T0** (die temp from a new
  thermal zone); userspace saves via `alsactl store`, restores at boot; Normal
  mode sends R0/T0 via `PARAM_ID_SP_TH_VI_R0T0_CFG`.
- New kcontrols/trigger: "Speaker Protection Operation Mode",
  "Speaker Protection Calibrate" (trigger), "Speaker Protection R0T0",
  "Speaker Protection T0" (live), "Speaker Protection Calibration State".

## Target hardware & the Hamoa problem

Tested on WSA8845: ThinkPad T14s Gen 6/Gen 7 (2×) and Glymur CRD (4×) —
both `wsa884x` and `wsa883x` get the VI capture DAI.

**The cautionary data point**: Fabian tested the RFC on a Lenovo Yoga Slim 7x —
**X1E80100/Hamoa with 4× WSA8845, the same silicon as the UX3607OA**. Card
probed, SP graph playback worked, but **calibration timed out** — V/I never
reached the DSP (amp stayed gated/silent). Hamoa's VISENSE din ports are
**10/11** vs **12/13** on Glymur; "is there anything Hamoa-specific on the
VISENSE path…" remained open at RFC time.

## Local machine state (Zenbook A16)

- card0 id `GLYMURASUSZenbo` — glymur-based custom machine name
- Kernel `7.3.6-ZenbookA16-*`: `snd-soc-wsa884x.ko` has only upstream strings
  (`SPKR`, `VISENSE Switch`, …) — **none of the series** (no
  thermal/VI-DAI/multi-direction/SP strings in any relevant .ko)
- Loaded: `snd_soc_wsa884x`, `soundwire_qcom`, `snd_soc_qcom_sdw`,
  `snd_soc_x1e80100`, `snd_q6apm`, `q6apm_dai`
- Topology: `ASUSTeK/*-tplg.bin` are symlinks → `X1E80100-Romulus-tplg.bin`
  (QRD, CoSA graph, **no SP/SP_VI modules**); firmware `adsp.mbn` 17.9 MB
  (ASUS package)
- UCM2 `x1e80100.conf` DMI regex matches T14s Gen6/Book 16 G7/Omnibook X/Zenbook
  A14 (2-speaker profile) and Yoga Slim 7x (4-speaker) — **no A16 match**; no
  "Speaker Protection" strings anywhere in UCM2

## What a port would need

1. Kernel with the v5 series (or the author's `glymur` WIP tree)
2. DT with Hamoa VISENSE ports (10/11 — calibration was still broken there at
   RFC time)
3. SP/SP_VI topology from `Srinivas-Kandagatla/audioreach-topology/tree/glymur`
4. UCM2 from `Srinivas-Kandagatla/alsa-ucm-conf/tree/glymur`

Author WIP trees: `github.com/Srinivas-Kandagatla/linux/tree/glymur`,
`.../audioreach-topology/tree/glymur`, `.../alsa-ucm-conf/tree/glymur`.

## Practical assessment

This is a **protection/thermal** feature (excursion + temperature limits), not
a sound-quality curve — the software REG limiter + per-driver limiters already
cover the audible side. Worth revisiting once the series merges, or to test the
`glymur` trees cautiously (custom kernel + DT + topology + UCM2, with Hamoa
calibration possibly still broken). Low urgency, medium effort.