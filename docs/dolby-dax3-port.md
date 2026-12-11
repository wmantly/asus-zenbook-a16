# Dolby DAX3 speaker-tuning port

Porting the Windows Dolby DAX3 software-APO speaker tuning of the Zenbook A16
(UX3607OA) into a PipeWire filter-chain graph.

## Hardware

- ASUS Zenbook A16 UX3607OA, Snapdragon X2 Elite (`qcom,glymur`), Debian 13 (trixie)
- 4× **WSA8845** smart amps over SoundWire (codec id `0217:0204`,
  modalias `sdw:m0217p0204v02c00`); ALSA exposes **4 channels**: woofers on
  FL/FR, tweeters on RL/RR
- Card id `GLYMURASUSZenbo` (glymur machine name), kernel
  `7.3.6-ZenbookA16-*`
- No subsystem ID visible on Linux, no `.acdb` on the Linux root — subsystem
  identification had to be done by tuning fingerprints (below)

## The Windows source

Driver package `SOCPackage_forWebSite_Qualcomm_Z_V1.312.4500.0_50616.exe`
extracts to a tree containing 14 Dolby tuning XMLs under
`Driver/Dolby/ext_qc_asus_consumer/`, one per AudioReach subsystem:

```
QCASD_DEV_0FCD_SUBSYS_{16D4,3511,3221,3231,1904,1304,1324,1EA3,1EF3,1FC3,1684,1694,1864}1043...
AUCD_DEV_0C29_SUBSYS_{12A4,1304}1043...
```

Each has up to 10 profiles (dynamic, movie, **music**, game, voice,
voice_onlinecourse, personalize 1–3, off) with per-profile
`tuning-cp` (core processor) and `tuning-vlldp` (virtual loudspeaker DSP)
sections, plus `operator_settings_asus_*.json` and `acdb_cal.acdb`.

### Which subsystem is this machine? — `16D41043`

Two independent fingerprints pinned it (no IDs on Linux to compare against):

1. **`1450` appears in exactly one file tree-wide** — the speaker-peq-filters
   of `QCASD_DEV_0FCD_SUBSYS_16D41043_AUCD_SUBSYS_16D41043.xml`, and its 4
   active PEQ filters (1450/+4.0/Q4, 7900/−5.0/Q6, 495/−9.3/Q5, 380/−4.0/Q5,
   2600 Hz disabled in Dolby) match the live chain exactly.
2. The 16D4 **music** `band_group` values (`3,-313,27590,486,100,47` etc.)
   match the ported MBC values.

`operator_settings_asus_default.json` → `default_profile` = `internal_speaker`
= **music**. (`35111043` is the only file where music AOP ≠ dynamic AOP; the
16D4 music profile is the authoritative source.)

### ADSP side: what's *not* there

Full ACDB analysis (`acdb_cal.acdb`, 524 KB) of the speaker playback path
(usecase key `[1,2,1,1,2,0x15]` → sink `0xb0000057`):

```
source pair (WR_SHARED_MEM_EP/VOL_CTRL/MFC/SPR/PCM_DEC) → SYNC → SPLITTER
→ SAL → PCM_CNV → LC3_ENC → GATE → HW-EP 0x70010e8   (+ LC3 control side-path)
```

Only real content: **VOL_CTRL soft volume** (40 ms linear ramp — PipeWire
replicates natively) + **2× SAL safety limiters** (+1.0/+0.7 dBFS clamp,
overshoot-only, near-transparent). No EQ, no DRE, no virtualizer, no per-device
WSA cal. ⇒ **Route B**: everything audible is host-side (the DAX3 APO), so it
ports into PipeWire; the remaining Windows gap is the WSA884x smart-amp side
(SP/SP_VI — see `sp-vi-speaker-protection.md`).

## Chain architecture (Round 1)

> Superseded: the live chain is described in § "Round 2" and the README.

```
app → omarchy_speaker_tuning (virtual sink, 2ch, priority 2500)
      │
      ├─ [stash] mbc_l/r (Dolby vlldp MBC) → reg_l/r (Dolby REG)   [inactive]
      │
      ├─ dpe0..3_l/r   Dolby speaker PEQ (bq_peaking)
      ├─ aop           Dolby audio-optimizer trim (para_equalizer_x32_stereo, 20 bands)
      ├─ hp0_l/r       135 Hz bq_highpass Q0.7071 (excursion, ~130 Hz knee;
      │                2nd-order since Round 1 — hp1 stage removed)
      │
      ├─ woofers: xlo0/1 bq_lowpass 2000 → weq0..4 → lim_woofer
      └─ tweeters: xhi0/1 bq_highpass 2000 → teq0..4 → lim_tweeter
                          │
      omarchy_speaker_tuning_output (passive, 4ch, dont-move/fallback, linger)
      → alsa_output.platform-sound HiFi Speaker (4ch 48 kHz)
```

Crossover rationale: phase-aligned 2 kHz LR4 hands off before the woofers'
2.5–2.7 kHz breakup null; tweeters are clean (<2 % THD) at 1.5 kHz. Measurement:
Shure MV7+ manual mode, all onboard DSP off, ≈+2.8 dB @ 4.2 kHz capsule-presence
compensation.

## Tuning tables

### Dolby speaker PEQ (live, from 16D4 music `speaker-peq-filters`)

| Node | Freq | Gain | Q |
|---|---|---|---|
| dpe0 | 1450 | +4.0 | 4.0 |
| dpe1 | 7900 | −5.0 | 6.0 |
| dpe2 | 495 | −9.3 | 5.0 |
| dpe3 | 380 | −4.0 | 5.0 |

(2600 Hz −4.5/Q5 disabled in Dolby itself.) The 495/380/1450 bands deliberately
overlap the measured per-driver EQ; the combination is what was A/B-verified.

### Per-driver EQ (measured, live)

Woofers (`weq0..4`): 195/+4.5/Q0.8, 545/−4.5/Q2.0, 915/+5.0/Q2.2,
1220/−6.0/Q3.0, 1570/+3.0/Q2.2
Tweeters (`teq0..4`): 2750/+2.5/Q2.0, 3950/−6.0/Q2.2, 5300/+3.5/Q2.0,
7150/−7.5/Q3.5, 9200 highshelf/+2.5/Q0.7071
Limiters (`lim_woofer/lim_tweeter`, `limiter_stereo`):
`{alr=0 boost=0 g_in=1.45 th=0.891}` — −1 dBFS peaks, ALR off, +3.2 dB headroom.

### AOP audio-optimizer (Round 1 notes; live table is 16D4 at 1/16 dB, see Round 2)

20 bands on the regulator center grid
`band_20_freq = 47,141,234,328,469,656,844,1031,1313,1688,2250,3000,3750,4688,5813,7125,9000,11250,13875,19688` Hz,
each a textbook-APO peaking biquad in `para_equalizer_x32_stereo`
(`ft_N`=1 Bell, `fm_N`=6 APO-DR, `f_N`/`q_N`/`g_N` per band).

Q derivation (DAX3 uses the bilinear transform, not BLT):

```
1/Q = 2·sinh( ln(2)/2 · BW · ω₀/sin(ω₀) ),  ω₀ = 2π·f/48000
BW  = log2(edge[k+1]/edge[k]);  edges = geometric means of adjacent centers
      (band0 lo = c/2, band19 hi = Nyquist 24000)
g_N = 10^(dB/20)   (LSP calc_apo_filter inverts with A = sqrt(fGain) ⇒ 10^(dB/20))
```

**Gains (raw XML values — ⚠ these are 1/16 dB, see Round 2; the Round-1 port read them as 0.01 dB):**

| Table | 20 band gains | Range |
|---|---|---|
| 12A4 dynamic (Round 1 live, won by ear at 0.01 dB units) | 0,0,58,26,−37,−50,−27,0,11,24,29,32,−11,−26,−5,54,29,64,40,53 | −0.50..+0.64 dB |
| **16D4 music (LIVE since Round 2, at 1/16 dB)** | −18,80,68,−41,−50,−20,−74,−112,−113,−30,−72,−92,−96,−62,−58,−58,−6,11,8,−2 | −1.13..+0.80 dB |

Q is identical for both tables (same center grid): 0.7553, 1.2131, 2.3511,
2.8612, 2.8692, 3.3876, 4.4052, 4.5028, 4.0264, 3.6718, 3.4157, 3.8045,
4.2929, 4.2719, 4.3203, 3.9297, 3.4217, 3.1091, 1.8870, 0.4881.

**A/B verdict (listen #4, 2026-12-09): 12A4 wins by ear** despite 16D4 being
the verified subsystem source — the deeper 16D4 cuts at 844/1031 Hz
(−1.12/−1.13 dB) likely suit ASUS's reference units better than this one.

### Dolby vlldp dynamics (Round-1 port, stashed inactive — ⚠ wrong units, see Round 2)

**MBC** (`mb_compressor_stereo`, 4 Dolby groups → LSP bands 1–4, bands 5–8
disabled): music is the *only* profile with `mb-compressor-enable=1`.
Band-group field decode: `[endBand, al(0.01 dB), cr(×10⁴), at(0.01 ms),
rt(0.1 ms), ?(47/16/13/5 — unported, maybe hold time)]`.

| Group | Bands | al (lin) | cr | at ms | rt ms |
|---|---|---|---|---|---|
| 0 | 0:3 (47–234 Hz) | 0.697429 | 2.7590 | 4.86 | 10.0 |
| 1 | 3:8 (328–1031) | 0.678422 | 3.0835 | 4.86 | 19.9 |
| 2 | 8:15 (1313–5813) | 0.676083 | 2.7590 | 1.76 | 25.0 |
| 3 | 15:20 (7125–19688) | 0.671429 | 2.7584 | 1.55 | 25.0 |

`scm`=0 Peak, `sscs`=5 Max (couples L/R detectors), `cm`=0 Downward.

**REG** (`mb_limiter_stereo`): 20 Dolby bands folded **3/2/3/2/3/2/3/2** into
the 8 LSP bands; groups 0:3, 3:5, 5:8, 8:10, 10:13, 13:15, 15:18, 18:20.
- `th_N` = most aggressive (lowest) `threshold_high` per group, 0.01 dB scale,
  linear `10^(dB/20)`: **0.963829, 0.758578, 0.744732, 0.722770, 0.683125,
  0.662979, 0.642688, 0.639735** (music `threshold_high[0]` = −32 = −0.32 dB;
  the dynamic profile's is −36)
- `sf_N` = geometric mean of the boundary band centers: 277.04, 554.67,
  1163.49, 1948.85, 4192.85, 6435.65, 12493.75
- `alr_N`=0 (Dolby's upward hi/lo window half isn't portable), `se_1..7`=1
- Everything else at defaults (lookahead 5 ms, stereo link 100, Herm Thin,
  unity pre/makeup, 5 ms at/rt)
- All values verified exact against the 16D4 music block (2026-12-09)

## Listening verdict timeline

1. **Raw ALSA** → baseline
2. **Per-driver EQ + crossover + limiters** → measured corrections
3. **+ Dolby PEQ** → "much better", kept (A/B winner over no-Dolby)
4. **+ MBC/REG dynamics** → audible, no clear winner → stashed neutral
5. **+ AOP (12A4)** → "much better now" (listen #3)
6. **16D4 swap + listen #4** → **12A4 wins**, standing config
7. **Round 1 (2026-12-10)** — 2nd-order HPF + 0 dBFS ceiling: "better, Windows
   still louder and fuller" (listen #5)
8. **Round 2 (2026-12-10)** — units corrected (AOP 16D4 full strength + 6 dB
   volmax): "better, still lacking" → + MBC (corrected) + 3 dB makeup + amps
   84/80 → + psychoacoustic bass: "bass better, ~3/4 of Windows" → + amps 87/83
   + 5 dB makeup: "louder, low-end distortion" → + bass-band limiter: **"not
   perfect, but good enough"** (listen #8)

## The louder/bass gap — Round 1 (2026-12-10)

After listen #4 (12A4 won): *"Windows is louder and has better bass."* Two
probes narrowed the field.

**ALSA volume path ruled out.** Card 0 (`GLYMURASUSZenbo`; `amixer` needs
`-c 0` — the PipeWire alias `platform-sound` is invalid there). Live values
match the UCM2 profile from FixItFoundry's `zenbook-a16-support` package
(`/usr/share/alsa/ucm2/Qualcomm/zenbook-a16/HiFi.conf`) exactly:

| Control | Value | Meaning |
|---|---|---|
| WSA/WSA2 RX0 (woofer) | 81/81 | −3 dB = max |
| WSA/WSA2 RX1 (tweeter) | 77/81 | −7 dB (deliberate 4 dB sensitivity match) |
| RX_MIX | 84/124 | 0 dB |
| PA ×4 | 6/6 | 0 dB = max |

Everything is at or near ceiling. The Windows soundgraph dump has no gain text
(module dump only), so Windows' RX setpoints are unknown; RX1 77→81 (+4 dB
tweeter) remains a Round-2 candidate but would detune the ear-validated
weq/teq balance (validated live at 81/77).

**Ceiling arithmetic.** The PCM is S16_LE 4ch 48 kHz, so the ALSA sink clips at
0 dBFS, and the lsp `limiter_stereo` `th` param's own max is 1.0 (pw-dump param
metadata). Windows SAL clamps at +1.0/+0.7 dBFS — we can't pass >0 dBFS, so
**0 dBFS is the hard ceiling** and +1 dB on peaks is the realistic gain.

**Bass.** The gap was our own 4th-order LR HPF (hp0+hp1 @ 135 Hz Q0.7071):
−11 dB @ 100 Hz, −18 dB @ 80 Hz vs Windows' full-range woofers, which get away
with it because Windows protects bass three ways we lack: SAL clamps, REG band 0
(47–234 Hz, th 0.963829 = −0.32 dBFS), and SP_VI hardware protection. Going
2nd-order recovers +5.3 dB @ 100 Hz, +8.6 @ 80, +14 @ 60.

**Round 1** (revert point: `config/audio/variants/pre-hpf.conf`):
1. Removed `hp1_l/r` → 2nd-order @ 135 Hz; `hp0:Out` now feeds `xlo0` + `xhi0`
   directly per side.
2. `lim_woofer`/`lim_tweeter` `th` 0.891 → 1.0 (−1 → 0 dBFS).

Verified: 0 `hp1` refs in pw-dump, both `th` params = 1.0, nodes running
`error=None`, tone test end-to-end (pw-cat → sink ×2, output → ALSA sink ×4,
all active F32P). Listen #5 verdict decides Round 2:
- bass still short → remove `hp0` too (full range) and/or reactivate the stashed
  REG for dynamic bass protection;
- boomy/distorted → restore `.pre-hpf`;
- still not loud enough → RX1 77→81 or port the music-profile volume-leveler DRC.

## Round 2 — the units error, dynamics, amp headroom (2026-12-10)

### The XML stores levels in 1/16 dB

Every level-type field of the DAX3 XML is in **1/16 dB** (Dolby DAP's
convention), not 0.01 dB as Round 1 assumed. The XML proves it internally:

| Field | Raw | 1/16 dB | 0.01 dB |
|---|---|---|---|
| `noise-gate-threshold` | −1440 | **−90 dB** | −14.4 dB |
| `volume-leveler-in/out-target` | −320 | **−20 dB** (DAP default) | −3.2 dB |
| `threshold_low` − `threshold_high` (every band) | −192 | **−12 dB** window | −1.9 dB |
| `array_20_n192` preset | −192 | −12 dB | — |
| `mb-compressor-target-power-level` | −80 | −5 dB | −0.8 dB |

Consequences for the Round-1 port:

- **AOP ran at 16 % strength.** 16D4 music at 1/16 dB is −1.1, **+5.0, +4.3**,
  −2.6, −3.1, −1.3, −4.6, −7.0, −7.1, −1.9, −4.5, −5.8, −6.0, −3.9, −3.6, −3.6,
  −0.4, +0.7, +0.5, −0.1 dB — a real bass lift at 141/234 Hz with 4–7 dB mid
  cuts. Round 1's "12A4 beats 16D4" verdict compared both at 16 %, where 16D4's
  bass lift was inaudible and only its cuts were left.
- **`volmax-boost 96` = +6 dB** (cp block; voice 64 = +4, off 0) was never ported.
- Regulator thresholds are −2 dB (bands 0–2) down to −24 dB (bands 15–19), not
  −0.02..−3.9 dB; MBC `al` is −19.6..−21.6 dB, not −3.1..−3.5 dB.

Modelled response change (Dolby PEQ + AOP + HPF, 16D4 1/16 dB + 6 dB vs Round 1):
+5.9 dB @ 60 Hz, +8.6 @ 100, +11.2 @ 141, +10.7 @ 200, +5.8 @ 300, ≈0 at
0.8–2.5 kHz, −1.4 @ 4 kHz, +5 @ 10–15 kHz.

### Two LSP default traps (they also explain Round 1's "neutral" dynamics)

1. **`mb_compressor_stereo` `envb` defaults to 1 = "Pink BT"** — a sidechain
   tilt that makes high bands detect 10+ dB hot. With it, the MBC clamped the
   tweeter band 9–20 dB *at every level*. Set `envb = 0`.
2. **`mb_limiter_stereo` `gb` / `gb_N` ("gain boost") default to 1** — the
   limiter normalises its output up by 1/threshold, so a "limiter" with low
   thresholds *raises* the band. Set `gb = 0` and all `gb_N = 0`.
3. Even with both fixed, `mb_limiter_stereo` band thresholds had **no effect**
   in filter-chain (th_1 from 0 down to −40 dB changed peaks < 2 dB). The bass
   limiter is therefore built from proven parts (below), not mb_limiter.

### Stages added in Round 2

- **AOP** — 16D4 table, `g_N = 10^(v/16/20)`, `g_out = 1.99526` (+6 dB volmax).
- **MBC** (`mbc`, one `mb_compressor_stereo`) — Dolby's 4 groups, `al = 10^(v/16/20)`
  (−19.6/−21.1/−21.3/−21.6 dB), `cr = v/10000`, attack `v/10` ms, release `v` ms
  (time units inferred — Round 1's 0.01 ms/0.1 ms gave 1.5–10 ms, which
  modulates inside a bass cycle), RMS detect, L/R linked (Max), `envb = 0`.
  Measured: inert at −24/−18 dBFS pink, ~1.3 dB on the woofer band at −10.
- **Psychoacoustic bass** (`vb*`) — LR4 lowpass 150 Hz → `mult` (x·x) → `sqrt`
  = |x| (full-wave rectifier: 2f −7.4 dB, 4f, 6f…; level tracks the bass
  linearly) → `dcblock` → LR4 highpass 150 + lowpass 450 → `mixer` Gain 2 = 2.0.
  PipeWire 1.4.2 builtins have no `abs`; `dcblock` ports are `In 1`/`Out 1`.
  Measured: +4.4 dB woofer level on a 50–110 Hz bass line, +0.8 dB on pink.
  `vbass-strong` stash = gain 4.0 (+9 dB).
- **Bass-band limiter** (`bs*`, `blim`) — LR4 split 280 Hz; bass half →
  `limiter_stereo` (th −14 dB, lk 5 ms, at 5, rt 80 ms, ovs 0); upper half →
  `delay` 5 ms; `mixer` sum. **Before** the 2 kHz crossover so its lookahead
  delays woofer and tweeter equally. Verified: summation within 0.4 dB at
  200/280/400/1000 Hz, clean single-peak impulse response, tone tests hold
  woofer peaks at −2.3 (150 Hz) / −6.1 (100 Hz) / −11.2 (70 Hz) dBFS for
  −3 dBFS input. `basslim-light` stash = −11 dB.
- **Limiters** `g_in` 1.0 → 1.7783 (+5 dB). On typical music the woofer
  limiter is already working; more software gain only compresses (A5 bought
  +2 dB at −18 dBFS pink, +0.8 dB at −10).

The Dolby **regulator** was not adopted: with corrected thresholds (group
power-sum + crest offset) it pulls the tweeters down 4–8 dB at normal levels —
correct for Dolby's protection model, but dull here, and the per-driver
limiters already protect.

### Amp headroom: the kernel cap

`snd-soc-x1e80100` calls `snd_soc_limit_volume()` on all four
`WSA[2] WSA_RX[01] Digital Volume` controls → `platform_max` 81 (−3 dB; the
register range is 0..124 = −84..+40 dB). Nothing in userspace can pass it.
`RX_MIX Digital Volume` (uncapped) is not in the path (`RX0 MIX INP = ZERO`).

With the woofer limiter already at 0 dBFS on real music, the cap is *the*
loudness ceiling. `kmod/wsa-unlimit` raises `platform_max` (restores on
unload). Steps by ear: 84/80 → better; 87/83 → louder, low-end distortion →
fixed by the bass-band limiter. 90 (+6 dB) was not tried.

**Risk**: Windows drives these amps with SP/SP_VI (V/I-sense thermal and
excursion model). Linux has none; the limiters stop clipping, not voice-coil
heating on sustained loud bass. The WSA8845 keeps its internal thermal/OCP/PBR
protection.

### Measurement method

Silent: a 4-ch `module-null-sink` (`meas_null`), a second filter-chain host
per variant with renamed nodes targeting it (`tools/mkhost.sh`), pink noise at
−24/−18/−10 dBFS RMS + a bass-line signal (`tools/mk.py`), `pw-record` of the
null-sink monitor, RMS/peak per channel (`tools/an.py`), tones/impulses
(`tools/meas2.sh`, `an2.py`, `gz.py`). **Gotcha:** WirePlumber restores a saved
volume onto `meas_in` (seen at 0.27 = −11 dB), shifting absolute levels between
runs — force 100 % after the node appears and compare only within one run.

## Open items

1. **`filter_coefficients` blob** — 16 B header + N×72 B records (two 36 B
   halves = 9 uint32 LE each; coefficients = Q15 int16s in w0,w1,w2,w4,w5,w6)
   + 64 B tail. Music blob: 11 records, high-Q resonators at 12 kHz
   (Q ≈ 83–357, +38..+51 dB peaks) — analysis filters, not the AOP bands; the
   h1 half matches the movie base-filter set. PEQ containment test: zero hits
   in all 9 blobs. Semantics open (DRE? decorrelation? speaker model?).
2. ~~MBC/REG reactivation~~ — done in Round 2 with corrected units (MBC live;
   regulator evaluated and left out). `variants/with-vlldp.conf` is the broken Round-1 port.
3. **band_group field 6** (47/16/13/5) — unported, maybe hold time.
4. **SP/SP_VI** — see `sp-vi-speaker-protection.md`.
5. ~~Round 2 loudness/bass candidates~~ — done (Round 2). Note
   `volume-leveler-enable` is 0 in the 16D4 music profile, so there is no leveler to port.
6. **Safe headroom** — SP/SP_VI would replace the static cap; until then the
   amp step is a deliberate risk trade.