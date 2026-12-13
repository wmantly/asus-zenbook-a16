# Tools

Variant generators and the silent measurement harness used in Round 2
(`docs/dolby-dax3-port.md` § "Measurement method"). Run from a scratch dir.

| File | What |
|---|---|
| `gen_units.py base out 16d4\|12a4 volmax_db g_in` | AOP table at 1/16 dB + volmax as `g_out` |
| `gen_dynamics.py base out C_dB wg_in tg_in mbc reg` | corrected MBC / regulator (+C crest offset) |
| `gen_vbass.py base out gain` | psychoacoustic bass after `mbc` |
| `gen_basslim.py base out split_hz th_db rt_ms` | split-band bass limiter after `vbmx` |
| `resp.py` | modelled magnitude response (pure Python) |
| `mk.py LEVEL` | pink noise `pinkNN.wav` at LEVEL dBFS RMS |
| `mkhost.sh variant.conf name` | standalone host config targeting `meas_null` |
| `meas.sh name` / `meas2.sh name` | play pink+bass / `tones.wav`, record the null sink |
| `an.py`, `an2.py`, `gz.py` | RMS/peak per channel, tone peaks, Goertzel |

Null sink: `pactl load-module module-null-sink sink_name=meas_null channels=4
channel_map=front-left,front-right,rear-left,rear-right` (unload afterwards).
Compare variants only within one run: WirePlumber restores saved volumes onto
`meas_in`, so absolute levels drift between runs.

## Power and platform tests

| File | What |
|---|---|
| `test-boot-setup.sh MODE` (root) | one-time GRUB test boot with a modified device tree: `parkmode-ss`, `parkmode-hs`, `cluster-idle`, `idle-states` |
| `idle-state-ab.sh [min] [label]` (root) | idle power (SPEL) plus CPU cluster/system idle-state entries, rejections and early wakes over one window |
| `spel-meter.sh [s] [label]` (root) | per-domain power from the SoC's energy meters |
| `check-updates.sh [days]` | news on everything in `docs/waiting-on.md` |
