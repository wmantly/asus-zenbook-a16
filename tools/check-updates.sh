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
echo "  speaker tuning: ours $(ls ~/.config/pipewire/omarchy-speaker-tuning.conf.d/90-tuning.conf 2>/dev/null || echo none), FixItFoundry's $(ls /etc/pipewire/pipewire.conf.d/60-zenbook-a16-speakers.conf 2>/dev/null || echo 'not installed yet')"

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
echo "  SP v6 (Srinivas): https://lore.kernel.org/all/?q=s%3A%22AudioReach+Active+speaker+protection%22"
echo "  ASUS BIOS:       ASUS support page for UX3607OA, Driver & Tools -> BIOS & Firmware"
