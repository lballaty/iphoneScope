#!/bin/zsh
# File: Tools/DeviceTests/test-mounting-touch-commands.sh
# Description: Mac regression test for check-mounting-logs.py --phase touch (build 10 regression run 3, 2026-12-27: the
#              iPad left open as the remote reconnected 1 s after mounting turned on and sent setPreviewLoupeArea(on:
#              false), which only crops the remote's own live pictures, and the touch test FAILed as if a touch had changed
#              the camera). No device: a throwaway log in a temporary folder holds every line a good touch run writes, plus
#              one command. Checks: a live-picture command from the remote (MountingRules.remoteViewCommands) PASSes and
#              is noted; a camera change from the remote (setZoom, setLensPosition, setExposureBias, setCaptureMode,
#              shutter) FAILs; a live-picture command asked by the camera phone (a touch) FAILs. Also run by
#              Tools/run-mac-checks.sh (DeviceTestScripts).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, batch fixes)
# Created: 2026-12-27
HERE="${0:A:h}"
TMP=$(mktemp -d)
fails=0
line() { printf '{"event":"%s","stage":"mark","time":"2026-12-27T01:09:%02dZ"}\n' "$1" "$2"; }
make_log() { # command line to put inside the mounting window
  {
    line 'mounting: ON [MOUNTING_ON] (asked by camera phone); shutter off, every capture blocked' 1
    line 'mounting: settings saved [MOUNTING_SAVED]: zoom 2.06×' 1
    line 'mounting: camera set [MOUNTING_SET]: zoom 1.00×' 1
    line 'mounting: screen switch [MOUNTING_SWITCH_TIME] on 0.20 s SELF-CHECK PASS' 1
    line 'mounting: screen shown [MOUNTING_SCREEN]' 2
    line "$1" 3
    line 'mounting: touches ignored [MOUNTING_TOUCH_IGNORED]: 10 taps' 4
    line 'mounting: Done tapped briefly [MOUNTING_DONE_SHORT]' 5
    line 'mounting: OFF [MOUNTING_OFF] (asked by camera phone (Done held 1.5 s)) after 46 s; shutter on again' 6
    line 'mounting: screen switch [MOUNTING_SWITCH_TIME] off 0.20 s SELF-CHECK PASS' 6
    line 'mounting: settings restored [MOUNTING_RESTORED]: zoom 2.06×' 7
    line 'mounting: restore SELF-CHECK PASS [MOUNTING_RESTORE_CHECK]: zoom 2.06×' 7
  } > "$TMP/log.jsonl"
}
expect() { # PASS|FAIL label command-line
  make_log "$3"
  out=$(python3 -I "$HERE/check-mounting-logs.py" "$TMP/log.jsonl" --since 2026-12-27T01:09:00Z --phase touch)
  got=${out%%:*}
  if [[ $got == $1 ]]; then echo "PASS $2"; else echo "FAIL $2: expected $1, got: ${out%%$'\n'*}"; fails=$((fails + 1)); fi
  [[ $1 == PASS && $out != *"remote live-picture command(s) accepted"* ]] && { echo "FAIL $2: not noted"; fails=$((fails + 1)); }
}
expect PASS "remote loupe area off (run 3)" 'command setPreviewLoupeArea(on: false, x: 0.7153, y: 0.526) (asked by remote)'
expect PASS "remote loupe drag" 'command moveLoupe(x: 0.4, y: 0.5) (asked by remote, last of a slider move)'
expect PASS "remote frame ack" 'command frameAck (asked by remote)'
expect PASS "remote live look" 'command setPreviewEnhanced(true) (asked by remote)'
expect FAIL "remote zoom" 'command setZoom(2.0) (asked by remote)'
expect FAIL "remote focus" 'command setLensPosition(0.5) (asked by remote, last of a slider move)'
expect FAIL "remote exposure" 'command setExposureBias(0.7) (asked by remote)'
expect FAIL "remote mode" 'command setCaptureMode(video) (asked by remote)'
expect FAIL "remote shutter" 'command shutter(delay: 0) (asked by remote) source=remote'
expect FAIL "loupe asked by the camera phone (a touch)" 'command setPreviewLoupeArea(on: true, x: 0.5, y: 0.5) (asked by camera phone)'
echo "test-mounting-touch-commands: $fails failed"
[[ $fails -eq 0 ]]
