# Webcam (OV02C10) and camera privacy switch

The A16's front camera is an OmniVision OV02C10 raw Bayer sensor behind the
Qualcomm camera subsystem (CAMSS). There is no CamX on Linux, so the picture
comes from libcamera's software ISP. FixItFoundry's kernel does the sensor and
CAMSS bring-up; this directory makes the camera usable in browsers.

```bash
config/camera/install.sh            # relay, WirePlumber rule, tuning, portal permission (no root)
config/camera/install.sh --privacy  # plus the camera-key privacy switch (sudo)
```

Then enable `chrome://flags/#enable-webrtc-pipewire-camera`, restart Chrome and
choose **Laptop Camera**.

**Expect meeting-grade, not good, video.** It's a 2 MP raw sensor run through
libcamera's software ISP with only black-level tuning, so the picture is soft,
noisy, flat in colour and dim in low light. Windows uses Qualcomm's hardware ISP
with full tuning. A calibrated tuning file (colour matrix, lens shading) or the
pending upstream `ov02c10` sensor helper would be the next steps. Help welcome.

## Requirements

- libcamera **0.7.1** and PipeWire **1.6.x**. Debian 13 ships libcamera 0.4,
  whose software ISP can't debayer this sensor's 10-bit packed format. Use
  `trixie-backports`:
  ```bash
  sudo apt install -t trixie-backports pipewire pipewire-pulse pipewire-alsa \
      pipewire-libcamera libspa-0.2-libcamera wireplumber libcamera-tools \
      gstreamer1.0-libcamera libcamera-ipa
  ```
- `python3-gi`, `gir1.2-gstreamer-1.0`, `gstreamer1.0-pipewire`.

## What each file does

| File | Purpose |
|---|---|
| `libcamera/*.yaml` | Software-ISP tuning (black level 4096) for libcamera 0.7, from FixItFoundry. The 0.4-era files used a `Lut` algorithm that 0.7 rejects (`Algorithm 'Lut' not found` → `IPA init failed`). |
| `zenbook-camera-relay` + `.service` | Publishes a PipeWire camera **"Laptop Camera"** (YUY2 1280×720@30). The real sensor runs only while an app is linked to it. When idle, the node carries one black frame a second and the sensor stays powered down. While streaming, the white privacy LED by the lens is on. |
| `60-no-libcamera-monitor.conf` | Hides WirePlumber's raw libcamera nodes (RGB only), so apps see just "Laptop Camera". |
| `zenbook-camera-privacy` + `.sudoers` | Root helper. `off` unbinds the OV02C10 and HM1092 drivers, so the sensors are unpowered and can't be opened, and lights the orange camera-key LED. `on` rebinds them. |
| `zenbook-camera-key` + `.desktop` | KDE launcher for the camera key: toggles the switch and shows a popup. |

## Why a relay: three traps, each hiding the next

1. **libcamera outputs only RGB.** The software ISP produces RGBA/BGRA/RGBx/BGRx.
   Debian's PipeWire builds only a dummy video converter, so PipeWire can't turn
   that into YUV.
2. **Chrome 159 only handles YUY2 from a stream-provided node.** NV12 and I420
   are offered and negotiated, then crash Chrome's video capture service on the
   first frame (`Detected crash of video capture service`; the track goes
   `ended`). YUY2 streams fine.
3. **WirePlumber 0.5.12 can't link a node without `media.type`.** Its linking
   scripts throw (`attempt to concatenate a nil value (field 'media.type')`)
   and nothing connects. GStreamer's `pipewiresink mode=provide` doesn't set
   it, so the relay sets `media.type=Video` itself.

And one outside the relay:

- **The portal can silently deny the camera.** Chrome asks
  `org.freedesktop.portal.Camera.AccessCamera`. If the permission store has
  `devices/camera` = `{'': ['no']}` for host apps, Chrome just reports
  *NotFoundError: Requested device not found*. Check with:
  ```bash
  gdbus call --session -d org.freedesktop.impl.portal.PermissionStore \
    -o /org/freedesktop/impl/portal/PermissionStore \
    -m org.freedesktop.impl.portal.PermissionStore.Lookup devices camera
  ```
  `install.sh` sets it to `yes`.

## Don't use v4l2loopback 0.15.0 on kernel ≥ 6.18

Debian 13's `v4l2loopback-dkms` 0.15.0 crashes kernel 7.3 the moment anything
queries the device (`Unable to handle kernel paging request` in
`vidioc_querycap`, triggered by udev's `v4l_id`). With it in
`/etc/modules-load.d`, the machine **won't boot**. Linux 6.18 changed the V4L2
per-file private data. Upstream fixed it in 0.15.3 ("use linux>=6.18 accessor
for v4l2->private_data"). The relay above needs no kernel module.

## Checks

```bash
systemctl --user status zenbook-camera-relay
cat /sys/bus/i2c/devices/*/power/runtime_status   # OV02C10 'suspended' when idle
cam -l                                             # both sensors listed
sudo -n /usr/local/sbin/zenbook-camera-privacy status
```
