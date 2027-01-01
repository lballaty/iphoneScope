#!/bin/zsh
# File: Tools/DeviceTests/transfer.sh
# Description: "Save photos on" regression (build 4 Part 2) on the wired camera phone and remote. Run inside run-all.sh
#              (--only "transfer"), which backs up and restores the settings. Steps: the in-app self-test
#              (-diagTransferTest: queue, hashes, self-checks, banner fit); the banner on both screens with the
#              longest sample text (-diagFakeTransfer storage); Remote singles ×2; video with Both; 2 photos queued
#              with no remote, camera relaunched, remote back; RAW sent; the link dropped while a RAW is arriving
#              and the remote back 6 s later. check-transfer-logs.py reads both logs (the oracle: every item confirmed
#              with matching hashes and saved once, the queue surviving the relaunch, the dropped item resent,
#              no self-check FAILED line, the banner fitting, the self-test PASS) and prints the transfer times.
#              Adds to Photos: iPad 6 photos (2 with RAW) and 1 video; camera phone 1 video. Times in transfer-check.txt.
#              Defects it guards: resend storm and Photos prompt refused (2026-12-11), access message loop (9dd1cef),
#              banner cut off at 320 pt, simulator on the real link (1aa6a43), duplicate after a dropped link.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): BLOCKED (and stop) when the
#               remote may not add photos
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1)
source "${0:A:h}/lib.sh"
needs_remote transfer "\"Save photos on\" (photos sent to the remote)"
require_unlocked

stopapp() {
  local pid
  pid=$(xcrun devicectl device info processes --device "$1" 2>/dev/null | grep -i "DigiScope.app/DigiScope" | awk '{print $1}' | head -1)
  [[ -n $pid ]] && xcrun devicectl device process terminate --device "$1" --pid "$pid" >/dev/null 2>&1
}

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam transfer_selftest 12 -diagTransferTest YES
cam banner_camera 6 -diagFakeTransfer storage
rem banner_remote 6 -diagFakeTransfer storage

rem remote_plain 5
# The remote must be allowed to add photos, or nothing is sent and nothing can be saved there: stop with the reason
# rather than 20 failures (final Build 5 device run 2026-12-15: justScope on the iPad had never been asked; nothing was
# in flight, so the drop step had nothing to drop either). The remote reports its access when it connects.
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/transfer-remote-access.jsonl"
access=$(log_since "$OUT/transfer-remote-access.jsonl" "$since" | grep -o '"event":"transfer: remote: Photos access [A-Za-z]*' | tail -1 | awk '{print $NF}')
if [[ -n $access && $access != allowed ]]; then
  result transfer BLOCKED "justScope on the remote may not add photos (Photos access: $access). On the remote: tap Allow… in the strip below the photo, or Settings > justScope > Photos; then run transfer again"
  stopapp "$C"; stopapp "$R"
  exit 0
fi
[[ -z $access ]] && say "note: the remote has not reported its Photos access yet; continuing"
cam remote_singles 40 -diagTransferSetting remote -diagCaptureMode single -diagZoom 1 -diagAutoShoot 2
cam both_video 45 -diagTransferSetting both -diagTransferVideo YES -diagCaptureMode video -diagAutoShoot 1
say "remote stopped (photos queue on the camera phone)"; stopapp "$R"; sleep 2
cam queued_no_remote 25 -diagTransferSetting remote -diagCaptureMode single -diagZoom 1 -diagAutoShoot 2
cam camera_relaunch_with_queue 8 -diagTransferSetting remote
rem remote_back 30
cam remote_raw 40 -diagTransferSetting remote -diagTransferRaw YES -diagCaptureMode single -diagRaw YES -diagZoom 1 -diagAutoShoot 1
# Drop: sending starts ~10-12 s after launch and a RAW pair takes ~6-8 s on shared Wi-Fi (2026-12-11 22:26).
cam drop_mid_transfer 15 -diagTransferSetting remote -diagTransferRaw YES -diagCaptureMode single -diagRaw YES -diagZoom 1 -diagAutoShoot 1
say "remote stopped mid-transfer"; stopapp "$R"; sleep 6
rem remote_back_after_drop 45

stopapp "$C"; stopapp "$R"; sleep 2
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/transfer-camera.jsonl"
pull "$R" Documents/Diagnostics/log.jsonl "$OUT/transfer-remote.jsonl"
rem transfer_cleanup_remote 5 -diagTransferCleanup YES
cam transfer_cleanup_camera 5 -diagTransferCleanup YES

python3 -I "$HERE/check-transfer-logs.py" "$OUT/transfer-camera.jsonl" "$OUT/transfer-remote.jsonl" --since "$since" > "$OUT/transfer-check.txt"
rc=$?
first=$(head -1 "$OUT/transfer-check.txt")
if [[ $rc -eq 0 ]]; then result transfer PASS "$first"; else result transfer FAIL "$first (details $OUT/transfer-check.txt)"; fi
