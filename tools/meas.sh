#!/bin/bash
v=$1
pipewire -c $PWD/host-$v.conf >/dev/null 2>&1 & HP=$!
sleep 3; pactl set-sink-volume meas_in 100%; pactl set-sink-volume meas_null 100%
for l in 24 18 10 bass; do
pw-record --target meas_null -P '{ stream.capture.sink=true }' --channels 4 --format f32 --rate 48000 out-$v-$l.wav & RP=$!
sleep 0.5; pw-play --target meas_in pink$l.wav & PP=$!
sleep 1.5; pw-dump > links-$v-$l.json; wait $PP; sleep 0.3; kill $RP; wait $RP 2>/dev/null
done
kill $HP; wait $HP 2>/dev/null
