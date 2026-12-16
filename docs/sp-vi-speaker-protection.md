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

## Target hardware — Glymur is the tested platform

Tested on WSA8845: ThinkPad T14s Gen 6/Gen 7 (2×) and the **Glymur CRD (4×)**;
both `wsa884x` and `wsa883x` get the VI capture DAI.

**The UX3607OA is Glymur** (`/proc/device-tree/compatible` =
`asus,zenbook-a16-ux3607oa qcom,glymur`, Snapdragon X2 Elite), i.e. the same
platform as the CRD the series was developed on, with the same 4× WSA8845
woofer/tweeter layout. (Earlier revisions of these notes called it Hamoa; that
was wrong.)

The cautionary data point is on the *other* platform: Fabian tested the RFC on
a Lenovo Yoga Slim 7x (**X1E80100/Hamoa**, 4× WSA8845). Card probed and SP graph
playback worked, but **calibration timed out**: V/I never reached the DSP.
Hamoa's VISENSE din ports are **10/11** vs **12/13** on Glymur, so that failure
is not expected to carry over here, but it hasn't been verified on retail Glymur.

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
2. DT for the A16 with the Glymur VISENSE ports (12/13, as on the CRD) and the
   VI capture DAI links
3. SP/SP_VI topology from `Srinivas-Kandagatla/audioreach-topology/tree/glymur`
4. UCM2 from `Srinivas-Kandagatla/alsa-ucm-conf/tree/glymur`

Author WIP trees: `github.com/Srinivas-Kandagatla/linux/tree/glymur`,
`.../audioreach-topology/tree/glymur`, `.../alsa-ucm-conf/tree/glymur`.

## Practical assessment

This is a **protection/thermal** feature (excursion + temperature limits), not
a sound-quality curve. Round 2 showed why it matters for sound anyway: without
it the kernel caps the amps at −3 dB, and that cap is the remaining loudness gap
to Windows. The repo works around it with `kmod/wsa-unlimit` plus a software
bass limiter, which does nothing about coil heating. SP is the proper
replacement.

Since this machine is Glymur, the author's `glymur` trees are a realistic test
target (custom kernel + DT + topology + UCM2). **Medium effort, now the
highest-value next step.** A data point and test offer were sent to the v5
thread on 2026-12-10.
**2026-12-11:** the series author replied on the thread (message
`cf80422e-d6cd-41ba-b97e-aadb99accfcb@oss.qualcomm.com`). He agrees the -3 dB
cap without SP is the loudness ceiling and that SP is the right way to go
louder safely. He plans to post **v6** "today or early next week" and to test
it end to end on the A16 himself, including the topology changes, then share
the details. Next step here: wait for v6 and its A16 notes, then test on this
machine, including calibration.

## v6 (2026-12-16): what's usable here

Checked 2026-12-16, read through the ratatoskr.run mirror and the author's GitHub trees (not lore).

- **Kernel:** v6 is 25 patches (base `6acc849bd56d`, a newer ASoC tree than 7.3).
  The author's `glymur` branch already has an **A16 DTS patch**: `ec973a546e49`
  "arm64: dts: qcom: glymur-asus-zenbook-a16: add WSA speaker protection VI feedback",
  +13/−7 on `glymur-asus-zenbook-a16-ux3607oa.dts` (same file name as FixItFoundry's),
  with VISENSE on ports 12/13 like the CRD.
- **Trial apply onto the pkg17 source** (23 patches: the series minus the CRD/T14s DTS, plus the A16 DTS;
  saved in `~/dev/a16-build/sp-trial/patches/`). The first patch already fails:
  pkg17 has `MAX_DEFAULT_CH_MAP_SIZE 8`, the series expects 12. A first lenient pass also
  failed 02 (soc-pcm/soc.h), 04 (qcom sdw), 19 (audioreach) and 22 (x1e80100). So it needs a
  real backport onto 7.3, not a straight apply.
- **Topology (the actual blocker):** `audioreach-topology` has
  `GLYMUR-ASUS-Zenbook-A16-UX3607OA.m4` (2026-08-31), but it has **no SP/SP_VI**. Only the
  GLYMUR-CRD (4-speaker cfg) and T14s topologies enable speaker protection. Without an SP
  topology the kernel patches do nothing.
- **UCM:** the author's `alsa-ucm-conf` `glymur` branch has CRD/T14s/Slim7x profiles with
  SP routing, none for the A16.
- **Plan:** wait for the A16 topology and notes the author said he would share, then backport
  or ask FixItFoundry to carry the series. Fallback: derive an A16 SP topology from the CRD's
  (same 4x WSA8845 layout).
