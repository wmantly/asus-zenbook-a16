#!/bin/bash
v=$1
pipewire -c $PWD/host-$v.conf >/dev/null 2>&1 & HP=$!
sleep 3
pw-record --target meas_null -P '{ stream.capture.sink=true }' --channels 4 --format f32 --rate 48000 t-$v.wav & RP=$!
sleep 0.5; pactl set-sink-volume meas_in 100%; pactl set-sink-volume meas_null 100%; echo "$v vol: $(pactl get-sink-volume meas_in | grep -oE '[0-9]+%' | head -1)"
pw-play --target meas_in tones.wav; sleep 0.3; kill $RP; wait $RP 2>/dev/null; kill $HP; wait $HP 2>/dev/null
