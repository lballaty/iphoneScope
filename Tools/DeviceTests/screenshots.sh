#!/bin/zsh
# File: Tools/DeviceTests/screenshots.sh
# Description: Screenshots of the layout on both devices without touches or UI Automation: each tab, both Colour
#              views, the More… card (Colour, Shoot), the loupe on and full screen, chosen with launch arguments
#              (-panelTab, -colourView, -cameraLoupe/-remoteLoupe, -cameraFullScreen/-remoteFullScreen, -diagShowMoreCard),
#              which only last for that launch and are not saved. Captured with `devicectl device capture
#              screenshot` into $OUT/screens/. The iPad is shot as it stands (upright or sideways: the file name
#              says which, from the picture's size). Run after a suite (the app installed); run-all part "screens".
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-12
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the camera phone's 10 screenshots (screens),
#               screens-remote SKIP
source "${0:A:h}/lib.sh"
require_unlocked
mkdir -p "$OUT/screens"

shot() {
  local dev=$1 name=$2
  xcrun devicectl device capture screenshot --device "$dev" --destination "$OUT/screens/$name.png" --timeout 30 >/dev/null 2>&1 \
    && say "screenshot $name" || say "screenshot $name FAILED"
}

# name | arguments (both phones use the same panel keys)
SETS=(
  "focus|-panelTab Focus"
  "expo|-panelTab Expo"
  "colour-wb|-panelTab Colour -colourView White balance"
  "colour-picture|-panelTab Colour -colourView Picture"
  "colour-more|-panelTab Colour -colourView Picture -diagShowMoreCard YES"
  "zoom|-panelTab Zoom"
  "shoot|-panelTab Shoot"
  "shoot-more|-panelTab Shoot -diagShowMoreCard YES"
)

for s in "${SETS[@]}"; do
  name=${s%%|*}; args=(${(s: :)${s#*|}})
  # "White balance" has a space: keep it one argument.
  [[ $name == colour-wb ]] && args=(-panelTab Colour -colourView "White balance")
  cam "screens_camera_$name" 7 "${args[@]}"
  shot "$C" "camera-$name"
done
cam screens_camera_loupe 7 -panelTab Focus -cameraLoupe YES
shot "$C" camera-loupe
cam screens_camera_full 7 -panelTab Focus -cameraFullScreen YES -cameraLoupe YES
shot "$C" camera-full-screen-loupe

if camera_only; then
  n=$(ls "$OUT/screens" | grep -c png)
  if [[ $n -ge 10 ]]; then result screens PASS "$n camera phone screenshots in $OUT/screens ($CAMERA_ONLY_WHY)"
  else result screens FAIL "$n of 10 camera phone screenshots (see run.log)"; fi
  remote_half_skip screens-remote "the remote's screenshots"
  cam camera_plain 5
  exit 0
fi
cam screens_camera_for_remote 8
for s in "${SETS[@]}"; do
  name=${s%%|*}; args=(${(s: :)${s#*|}})
  [[ $name == colour-wb ]] && args=(-panelTab Colour -colourView "White balance")
  rem "screens_remote_$name" 8 "${args[@]}"
  shot "$R" "remote-$name"
done
rem screens_remote_loupe 8 -panelTab Focus -remoteLoupe YES
shot "$R" remote-loupe
rem screens_remote_full 8 -panelTab Focus -remoteFullScreen YES
shot "$R" remote-full-screen

# Which way the iPad stood (wider than tall = sideways).
size=$(sips -g pixelWidth -g pixelHeight "$OUT/screens/remote-focus.png" 2>/dev/null | awk '/pixel/ {print $2}' | paste -sd x -)
say "iPad screenshots taken at ${size:-unknown} px ($( [[ ${size%x*} -gt ${size#*x} ]] && echo sideways || echo upright ))"
n=$(ls "$OUT/screens" | grep -c png)
if [[ $n -ge 20 ]]; then result screens PASS "$n screenshots in $OUT/screens"; else result screens FAIL "$n of 20 screenshots (see run.log)"; fi
cam camera_plain 5
rem remote_plain 5
