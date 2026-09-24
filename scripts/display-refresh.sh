#!/usr/bin/env bash
# Switch the Framework's internal panel between 120Hz and 60Hz via niri IPC.
# 60Hz cuts idle/media playback power draw; VRR stays on-demand
# (modules/niri/niri/cfg/display.kdl), so panel self-refresh survives at idle.
# Runtime-only: a niri config reload or restart restores 120Hz.
set -euo pipefail

target="${1:-toggle}"

snapshot=$(niri msg outputs)
output=$(printf '%s\n' "$snapshot" | awk '
  index($0, "Output ") == 1 && /\(eDP[0-9-]+\)/ {
    match($0, /\(eDP[0-9-]+\)/)
    print substr($0, RSTART + 1, RLENGTH - 2)
    exit
  }')

if [[ -z "$output" ]]; then
  echo "display-refresh: no internal (eDP) output found" >&2
  exit 1
fi

# "  Current mode: 2880x1920 @ 120.000 Hz (preferred)" -> "2880x1920 120.000"
mode_info=$(printf '%s\n' "$snapshot" | awk -v tag="($output)" '
  index($0, "Output ") == 1 && index($0, tag) {
    getline
    print $3, $5
    exit
  }')
resolution=${mode_info%% *}
refresh=${mode_info##* }

if [[ -z "$resolution" || -z "$refresh" ]]; then
  echo "display-refresh: could not read the current mode of $output" >&2
  exit 1
fi

case "$target" in
  60) wanted=60.000 ;;
  120) wanted=120.000 ;;
  toggle)
    if [[ "$refresh" == "120.000" ]]; then
      wanted=60.000
    else
      wanted=120.000
    fi
    ;;
  *)
    echo "usage: display-refresh [60|120|toggle]" >&2
    exit 2
    ;;
esac

niri msg output "$output" mode "${resolution}@${wanted}"
