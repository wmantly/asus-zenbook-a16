# Graph variants

Each file is a complete `90-tuning.conf`. To try one:

```bash
cp <variant>.conf ~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf
systemctl --user restart omarchy-speaker-tuning && sleep 4
pactl info | grep -i 'default sink'   # must be omarchy_speaker_tuning
```

Restore the live graph with `config/audio/90-tuning.conf`.

| Variant | What | Notes |
|---|---|---|
| `basslim-light.conf` | Live chain, bass limiter −11 dB instead of −14 | More bass punch, less margin at amps 87 |
| `vbass-hot.conf` | Live chain without the bass limiter | Distorts low bass at amps 87; fine at the stock cap |
| `vbass-strong.conf` | Psychoacoustic bass at gain 4.0, makeup +3 dB | ~+9 dB on bass lines, can get boomy |
| `vbass.conf` | Psychoacoustic bass at gain 2.0, makeup +3 dB | |
| `dolby16d4-mbc-hot.conf` | 16D4 AOP + volmax + MBC, makeup +5 dB | No bass enhancer |
| `dolby16d4-mbc.conf` | Same, makeup +3 dB | |
| `dolby16d4.conf` | Units-corrected AOP (16D4) + 6 dB volmax only | First Round-2 step |
| `dolby12a4.conf` | 12A4 AOP at full strength + volmax | Brighter alternative table |
| `pre-units.conf` | Round 1 chain (XML read as 0.01 dB) | Revert point |
| `aop16d4.conf` | Round 1 with the 16D4 AOP at 16 % strength | Historical |
| `with-vlldp.conf` | Round 1 dynamics port | ⚠ Wrong units and both LSP traps; kept for history |
| `pre-hpf.conf` | Pre-Round-1 baseline (4th-order HPF, −1 dBFS ceiling) | Historical |

All variants target the same nodes and ALSA sink as the live graph.
