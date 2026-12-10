# PipeWire speaker-tuning setup & operations

How the tuning chain runs on this machine, and everything learned operating it.

## File layout

```
~/.config/pipewire/
├── omarchy-speaker-tuning.conf              # host client config (own pipewire client)
└── omarchy-speaker-tuning.conf.d/
    ├── 90-tuning.conf                       # THE GRAPH (active; 12A4 AOP table)
    ├── 90-tuning.conf.aop16d4               # 16D4 AOP variant stash
    ├── 90-tuning.conf.aop12a4               # 12A4 AOP variant (= active copy)
    ├── 90-tuning.conf.with-vlldp            # dynamics stash (mbc_l/r + reg_l/r)
    ├── 90-tuning.conf.pre-hpf               # pre-Round-1 baseline (4th-order HPF, −1 dBFS)
    ├── 90-tuning.conf.pre-aop               # pre-AOP base (no aop node)
    ├── 90-tuning.conf.pre-vlldp             # pre-dynamics base
    ├── 90-tuning.conf.pre-dolby             # pre-Dolby base
    └── 90-tuning.conf.orig                  # original

~/.config/wireplumber/wireplumber.conf.d/
└── 50-zenbook-speakers.conf                 # ALSA sink rules:
                                             #   description "Built-in Speakers (raw)",
                                             #   priority.session=200, suspend-timeout=0,
                                             #   resample.quality=10

~/.config/systemd/user/
└── omarchy-speaker-tuning.service           # runs: pipewire -c omarchy-speaker-tuning.conf
                                             #   After/Requires pipewire, Wants wireplumber,
                                             #   PartOf pipewire.service, Restart=on-failure,
                                             #   ExecStartPost: default-sink retry loop
```

The host config exists so the tuning graph runs in its **own PipeWire client**
(`pipewire -c omarchy-speaker-tuning.conf`, its own PID) rather than merging into
the stock server host. A stock **`filter-chain.service`** (PID varies, loads
`/usr/share/pipewire/filter-chain.conf`) also exists on Omarchy — with no
`~/.config/pipewire/filter-chain.conf.d/` it hosts an **empty** fragment set and
is harmless. Note the tuning host's fragments live in
`omarchy-speaker-tuning.conf.d/` — different directory, no collision.

The chain registers two nodes (node **IDs churn every restart** — always match on
`node.name`):

- `omarchy_speaker_tuning` — virtual **sink** (2ch FL/FR, priority 2500,
  `node.linger=true`), what apps play into
- `omarchy_speaker_tuning_output` — passive **source** (4ch, dont-move,
  dont-fallback, linger, `target.object=alsa_output...Speaker__sink`)

## The default sink IS the audio path

Apps auto-link to the **default sink**. It drifts (WirePlumber/HDMI churn) — and
when it drifts to an HDMI output, *nothing exercises the chain*. Fixes, in order
of robustness:

1. The unit's `ExecStartPost` re-sets it after every restart (retries 20×0.25 s,
   always exits 0):
   ```
   ExecStartPost=/bin/sh -c 'i=0; while [ $i -lt 20 ]; do pactl set-default-sink omarchy_speaker_tuning 2>/dev/null && exit 0; i=$((i+1)); sleep 0.25; done; exit 0'
   ```
2. Manual: `pactl set-default-sink omarchy_speaker_tuning` (by NAME —
   `wpctl set-default` to the ALSA sink goes the wrong way, bypassing tuning).

`default.configured.audio.sink` metadata can survive a restart yet not be
honored, hence the explicit set. (Stream-restore dir was empty — drift source
is not stream restore.)

## A/B procedure (params are baked at graph construction)

Filter-chain exposes only standard params (volume, mute, channelMap…) on the
chain node; internal LV2/bq controls are **not runtime-settable**. A/B = swap
the fragment + restart:

```bash
D=~/.config/pipewire/omarchy-speaker-tuning.conf.d
cp $D/90-tuning.conf.aop12a4 $D/90-tuning.conf     # or .aop16d4 / .with-vlldp
systemctl --user restart omarchy-speaker-tuning
sleep 4                                             # registration takes ~2 s!
pactl info | grep -i 'default sink'                # must be omarchy_speaker_tuning
```

## Verification

```bash
pw-dump > /tmp/v.json        # dump to FILE (heredoc eats pipe stdin)
python3 - << 'EOF'
import json
d = json.load(open('/tmp/v.json'))
for x in d:
    if x.get('type') == 'PipeWire:Interface:Node':
        p = x['info'].get('props', {})
        if 'tuning' in (p.get('node.name') or ''):
            print(x['id'], p['node.name'], x['info'].get('state'), x['info'].get('error'))
for x in d:
    if x.get('type') == 'PipeWire:Interface:Link':
        p = x['info']['props']
        print(p['link.output.node'], '->', p['link.input.node'], p['link.input.port'])
EOF
```

`error=None` on both nodes + the passive links to the ALSA sink resolving
proves the whole graph constructed (filter-chain validates links at build).

End-to-end audio test (exercises **real app routing**):

```bash
pw-cat -p /tmp/aop_test.wav &      # NO --target: follows the default sink
sleep 1.2; pw-dump > /tmp/t.json; wait
```

`--target omarchy_speaker_tuning` links pw-cat *directly* to the capture node —
useful in isolation, but it **bypasses default-sink routing**, so it does not
prove what apps hit. Use plain auto-target for the real test.

## Gotchas (all learned the hard way)

- **Registration delay**: a `pw-dump` immediately after restart shows the OLD
  graph (no tuning nodes); ~2 s later both nodes appear `error=None`. A
  "disappearing nodes" incident was exactly this. Always `sleep 4` first.
- **Node IDs churn** every restart (capture 126→103→143→46→81→82…, output
  similar). Key off `node.name`, never IDs.
- **`wpctl status` lists the chain under *Filters*** (`filter-chain-NNNNN-N`),
  not Sinks — easy to miss.
- **PortConfig / `adapter.auto-port-config`**: the property is **not implemented
  in PipeWire 1.4.2** (zero `strings` hits in every pipewire/wireplumber
  binary). Doesn't matter: `libpipewire-module-adapter` already configures
  ports as `mode=dsp` at creation. A "RAW lock" hypothesis was closed as moot.
- **pw-dump quirks**: link props are hyphenated (`link.input.node`) but
  PortConfig keys are not (`mode`, `direction`…); link **node refs** are
  `output-node-id`/`input-node-id` (not `output_node`/`input_node`);
  `info.params` is a dict; `metadata` shape varies (dict or list); guard
  `isinstance`. Filter-chain graph nodes expose params as `node:port`
  (e.g. `lim_woofer:th`) on the sink node — internal graph nodes are not
  top-level nodes.
- **amixer card**: `pactl list cards short` shows the PipeWire alias
  (`platform-sound`); amixer rejects it — use `-c 0`.
- **Limiter ceiling**: the hw PCM is S16_LE → the ALSA sink clips at 0 dBFS,
  and lsp `limiter_stereo` `th` max = 1.0. Windows SAL +1.0/+0.7 dBFS is
  unreachable above that; 0 dBFS is the hard ceiling.
- **pw-cat** has no `-l` flag — use `--latency`.
- **`filter-chain` host collision**: none, as long as
  `~/.config/pipewire/filter-chain.conf.d/` doesn't exist (the stock host's
  fragment dir). The tuning host reads its own `omarchy-speaker-tuning.conf.d/`.
- `journalctl --user -u omarchy-speaker-tuning` may be empty; filter by
  `--_PID=<tuning pipewire pid>`.
- `PartOf=pipewire.service` means restarting the server cascades to the unit
  (and vice versa).

## ALSA side

- PA sink ids: HDMI2/HDMI1/HDMI0/**Speaker (4ch 48 kHz)**; the virtual sink
  appears as a PA sink too (float32le 2ch).
- WSA controls: `amixer -c 0 cget numid=N` (names have quirks — use numids;
  the `pactl` alias `platform-sound` is **invalid** for amixer): 28/29 = WSA
  RX0/RX1 Digital Volume, 59/60 = WSA2 RX0/RX1, 30/31 + 61/62 = RX_MIX,
  9/40 = Woofer L/R PA Volume, 17/48 = Tweeter L/R PA Volume.
  `numctl='WSA WSA_RX0 Digital Volume'` matches nothing.
- Live values (2026-12-10): RX0 (woofer) 81/81 = −3 dB max; RX1 (tweeter)
  77/81 = −7 dB; RX_MIX 84/124 = 0 dB; PA 6/6 = 0 dB max. All at/near
  ceiling — the ALSA path is not the loudness gap. hw: S16_LE 4ch 48 kHz,
  period 480.
- UCM2: hand-written profile
  `/usr/share/alsa/ucm2/Qualcomm/zenbook-a16/HiFi.conf` (+
  `conf.d/glymur/ASUSTeKCOMPUTERINC.-ZenbookA16UX3607OA-1.0-UX3607OA.conf`
  symlink) sets RX0=81/RX1=77 ×2 codecs, PA=6 ×4, COMP on, VISENSE off —
  matches live state exactly; the weq/teq tuning was ear-validated at 81/77.