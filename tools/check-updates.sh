#!/bin/sh
# Check everything listed in docs/waiting-on.md for news. Read-only, no sudo.
# Needs: gh (logged in), curl, python3.  Usage: tools/check-updates.sh [days]
# Shows issues/commits/firmware changed in the last N days (default 14) plus local state.
days=${1:-14}
since=$(date -d "-$days days" +%F)
FIF=FixItFoundry/zenbook-a16-linux
py() { python3 -I -c "$1"; }

echo "== Local state"
echo "  kernel:   $(uname -r)"
echo "  BIOS:     $(cat /sys/class/dmi/id/bios_version 2>/dev/null)"
fw=$(journalctl -k -b --no-pager 2>/dev/null | grep -o 'QC_IMAGE_VERSION_STRING=[^ ]*' | tail -1 | cut -d= -f2)
echo "  Wi-Fi fw: ${fw:-(needs root: sudo dmesg | grep fw_build_id)}"
echo "  ASPM:     $(cat /sys/module/pcie_aspm/parameters/policy)"
echo "  speaker tuning: ours $(ls ~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf 2>/dev/null || echo MISSING)"
[ -e /etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf ] && echo "  !! FixItFoundry's speaker tuning is linked again (support upgrade?): sudo rm /etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf"
amp=$(amixer -c 0 cget "name=WSA WSA_RX0 Digital Volume" 2>/dev/null | sed -n 's/.*: values=\([0-9]*\).*/\1/p' | head -1)
echo "  amp level: ${amp:-?} (87 = wsa_unlimit active; 81 = rerun kmod/wsa-unlimit/install.sh)"

echo; echo "== Our FixItFoundry issues (new comments since $since are shown)"
for n in 18 19 20 24 25; do
  gh issue view $n -R $FIF --json number,title,state,updatedAt,comments --jq \
    '"#\(.number) \(.state) upd \(.updatedAt[:10]) \(.comments|length) comments | \(.title[:70])",
     (.comments[] | select(.createdAt[:10] >= "'"$since"'") | "    \(.createdAt[:10]) \(.author.login): \(.body | gsub("\n";" ") | .[:300])")' 2>&1
done

echo; echo "== FixItFoundry releases and commits since $since"
gh release list -R $FIF --limit 3 2>&1 | sed 's/^/  /'
gh api "repos/$FIF/commits?since=${since}T00:00:00Z&per_page=30" --jq '.[] | "  \(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:100])"' 2>&1

echo; echo "== Qualcomm kernel-topics (qualcomm-linux/kernel-topics: Qualcomm's staging for qcom-next), since $since"
echo "   (keyword filter: glymur, USB/dwc3/eusb2/qmp, msm DP/MST/PSR/eDP, ath12k/QCC2072, idle/power, spel)"
QT=qualcomm-linux/kernel-topics
for b in early/hwe/glymur tech/all/dt/glymur tech/bus/usb/all tech/mm/drm tech/net/ath tech/pm/power; do
  gh api "repos/$QT/commits?sha=$b&since=${since}T00:00:00Z&per_page=50" --jq '.[] | "\(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:110])"' 2>/dev/null \
    | grep -iE 'glymur|x2e|dwc3|eusb2|repeater|qmp|xhci|usb|msm/dp|mst|psr|edp|panel|ath12k|qcc2072|wcn7850|idle|cpuidle|pmdomain|rpmh|spel|powercap' \
    | sed "s|^|  [$b] |"
done

echo; echo "== zenbook-a16-dkms (rafi67000's copy of a deleted A16 bring-up project, FixItFoundry#26), commits since $since"
echo "   (source of the idle-states test boot; also EAS model, standby notifications, eDP link-training fixes)"
gh api "repos/rafi67000/zenbook-a16-dkms/commits?since=${since}T00:00:00Z&per_page=20" --jq '.[] | "  \(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:100])"' 2>&1
gh issue view 26 -R $FIF --json state,comments --jq '"  #26 \(.state), \(.comments|length) comments",
   (.comments[] | select(.createdAt[:10] >= "'"$since"'") | "    \(.createdAt[:10]) \(.author.login): \(.body | gsub("\n";" ") | .[:300])")' 2>&1

echo; echo "== Speaker protection (Srinivas Kandagatla's WIP trees; waiting for an A16 topology), since $since"
echo "   (see docs/sp-vi-speaker-protection.md; v6 posted 2026-12-16, A16 DTS patch ec973a546e49 already on his linux/glymur)"
SK=Srinivas-Kandagatla
gh api "repos/$SK/linux/commits?sha=glymur&since=${since}T00:00:00Z&per_page=60" --jq '.[] | "\(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:100])"' 2>/dev/null \
  | grep -iE 'zenbook|a16|speaker|audioreach|wsa|vi sense|q6apm|sdw|soundwire' | sed 's|^|  [linux/glymur] |'
for b in $(gh api "repos/$SK/audioreach-topology/branches?per_page=100" --jq '.[].name' 2>/dev/null); do
  gh api "repos/$SK/audioreach-topology/commits?sha=$b&since=${since}T00:00:00Z&per_page=30" --jq '.[] | "\(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:100])"' 2>/dev/null \
    | sed "s|^|  [topology/$b] |"
done
a16=$(gh api "repos/$SK/audioreach-topology/contents/GLYMUR-ASUS-Zenbook-A16-UX3607OA.m4?ref=glymur" --jq .content 2>/dev/null | base64 -d 2>/dev/null)
if printf '%s' "$a16" | grep -qiE 'SPEAKER_PROTECTION|speaker-protection|sp-vi|_SP_|4spkr'; then
  echo "  !! A16 topology on topology/glymur now mentions speaker protection: time to test"
else
  echo "  A16 topology (topology/glymur): no speaker protection yet"
fi
gh api "repos/$SK/alsa-ucm-conf/commits?sha=glymur&since=${since}T00:00:00Z&per_page=30" --jq '.[] | "\(.sha[:7]) \(.commit.committer.date[:10]) \(.commit.message | split("\n")[0][:100])"' 2>/dev/null \
  | sed 's|^|  [ucm/glymur] |'
gh api "repos/$SK/alsa-ucm-conf/git/trees/glymur?recursive=1" --jq '.tree[].path' 2>/dev/null | grep -iE 'zenbook|a16|ux3607' | sed 's|^|  !! A16 UCM file: |'

echo; echo "== lsp-plugins#689"
gh issue view 689 -R lsp-plugins/lsp-plugins --json state,updatedAt,comments --jq \
  '"  \(.state) upd \(.updatedAt[:10]), \(.comments|length) comments",
   (.comments[] | select(.createdAt[:10] >= "'"$since"'") | "    \(.createdAt[:10]) \(.author.login): \(.body | gsub("\n";" ") | .[:300])")' 2>&1

echo; echo "== linux-firmware: ath12k/QCC2072 (our Wi-Fi card), last 3 changes"
curl -s --max-time 20 'https://gitlab.com/api/v4/projects/kernel-firmware%2Flinux-firmware/repository/commits?path=ath12k/QCC2072&per_page=3' \
  | py 'import json,sys
try:
    for c in json.load(sys.stdin): print("  "+c["committed_date"][:10]+" "+c["title"][:100])
except Exception as e: print("  (could not fetch:", e, ")")'

echo; echo "== Check by hand (lore.kernel.org blocks scripts; use a browser)"
echo "  MST series:      https://lore.kernel.org/all/?q=s%3A%22msm%2Fdp%22+s%3AMST"
echo "  SP v6+ thread:  https://lore.kernel.org/all/?q=s%3A%22AudioReach+Active+speaker+protection%22"
echo "                  (mirror, fine to script lightly: https://ratatoskr.run/linux-sound/2026/12/18170000/t)"
echo "  ASUS BIOS:       ASUS support page for UX3607OA, Driver & Tools -> BIOS & Firmware"
