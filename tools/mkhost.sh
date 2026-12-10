#!/bin/bash
# mkhost.sh variant.conf name
H=~/.config/pipewire/omarchy-speaker-tuning.conf
{ sed '/^context.modules/,$d' $H; sed -n '/^context.modules/,$p' $H | sed '$d'; sed -n '/^context.modules = \[/,$p' $1 | sed '1d'; } \
 | sed -e 's/"omarchy_speaker_tuning_output"/"meas_out"/; s/"omarchy_speaker_tuning"/"meas_in"/; s/alsa_output.platform-sound.HiFi__Speaker__sink/meas_null/; s/priority.driver   = 2500/priority.driver = 1/; s/priority.session  = 2500/priority.session = 1/' > host-$2.conf
