# Volume-up hold to lock focus and exposure

**File:** Design/Volume-Hold-Lock.md
**Description:** Plan J6 (research R5): a short press of volume up stays the shutter, holding it 0.5 s toggles the focus and exposure lock. One behaviour for the iPhone and Android camera phones.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)

Release plan J6: "R5 volume-up as focus or exposure lock (hold = lock; a press stays the shutter, so clickers keep working)".

## Behaviour (both phones)

- **Volume up, short press** (shorter than 0.5 s): the photo, as before. Bluetooth shutter clickers send volume up, so they keep working.
- **Volume up, held 0.5 s**: toggles the lock while the button is still down; letting go then does nothing more (never a photo after a lock).
  - No lock on: the same AE/AF lock as the press-and-hold on the live picture (Design/Press-And-Hold.md), at the picture's centre, with the same yellow **AE/AF LOCK** label and message. In manual focus or manual exposure only the automatic one is locked (AE LOCK / AF LOCK), as the picture hold.
  - The hold's lock on: back to automatic. iPhone: by what was locked (both → continuous auto focus and exposure; AF only → focus auto, the manual exposure kept; AE only → exposure auto, the focus kept). Android: `unlockTap` (clears the lock, manual settings stay). Message "Focus and exposure unlocked".
- **Volume down and Camera Control**: unchanged (the shutter).
- **Setting**: Shoot → More… → **Side buttons: Off / Photo / Photo + hold lock** (CS: "Boční tlačítka: Vyp. / Fotka / Fotka + zámek"), one row for the two settings ("side buttons take a photo" and the hold). **Photo + hold lock** is the default. **Photo**: volume up is exactly the shutter it was. **Off**: the volume buttons change the volume (for a clamp that presses them). Decision at the build 13 merge (lead's worker, for the operator's review): the first version had two switches ("Side buttons take a photo" and "Hold volume up to lock focus and exposure"); together they pushed Aspect ratio under the More… card's footer at 320 dp in English and Czech (Android layout matrix AND-CARD-SHOOT-MORE FAIL on the emulator), so they became one choice row on both platforms (Android `side-buttons-0..2`, iPhone menu picker `sideButtonsPicker`; rules `SideButtonsChoice` in VolumeHold.swift / VolumeHold.kt). Off keeps the hold setting for when the buttons come back on.
- **Mounting mode**: no hold; the press goes where it always went (logged as ignored).

## When the photo fires, and the delay it costs (decision)

- A press cannot be both a photo and a hold, so the photo must wait until the button comes up: only then is it known that the press was short.
- **iPhone: no added delay.** The shutter already fired on the capture event's `ended` phase before J6 (MountingCapture `sideButtonEvent`). Volume up is now the capture event's **secondary action** (`onCameraCaptureEvent(isEnabled:primaryAction:secondaryAction:)`, iOS 18; AVCaptureEventInteraction: primary = volume down and Camera Control, secondary = volume up), so the photo still comes at `ended`.
- **Android: the photo moves from the key down to the key up for volume up only.** The cost is the length of the press: a clicker's tap is typically 60–200 ms down-to-up, a finger press 80–250 ms (to be measured on the Pixel / Galaxy with the playbook below; the log line carries each press's `heldMs`). Volume down still fires on the key down, so anyone who wants the old timing uses volume down, or turns the hold off.
- Alternative rejected: photo on press plus lock on hold. Every hold would also take an unwanted photo, at the most shake-prone moment.

## Logging (always on, with values)

- iPhone: `side button: volume up released after 132 ms [VOLUME_HOLD] – shutter`, `… held after 500 ms [VOLUME_HOLD] – lock at the centre; lock was none, now both`, `… released after 812 ms [VOLUME_HOLD] – nothing (the hold already toggled the lock)`, `… cancelled after … – nothing`; the setting's change `volume up hold to lock: on|off`. The shutter's own `[SIDE_BUTTON_EVENT]` line follows as before.
- Android: event `side_button.volume_hold` (`code` VOLUME_HOLD, `heldMs`, `step` lock / unlock / shutter / nothing, `lockBefore`, `lockAfter`, `line` with the same words), `volume_hold.setting`.

## Code and checks

- Rules: `DigiScope/VolumeHold.swift` (Foundation only) and `android/.../VolumeHold.kt` (same values: 500 ms, release and toggle rules, log line).
- iPhone wiring: `DigiScope/VolumeHoldCapture.swift` (CameraModel `volumeHoldToggleLock`, `VolumeHoldTracker` with the 0.5 s timer), `CameraScreen.swift` (`volumeUpCaptureEvent`), `ControlPanel.swift` (the switch).
- Android wiring: `MainActivity.kt` (onKeyDown / onKeyUp; the timer is a main-thread `postAtTime(downTime + 500)`), `CameraController.kt`, `CameraScreen.kt` (the switch).
- Mac check `Tools/VolumeHold/VolumeHoldCheck` (in `Tools/run-mac-checks.sh`): the rules, the log line, and a source scan that volume up stays the secondary action and that Android's hold is 500 ms. Android JVM `VolumeHoldTest`.
- Cost: nothing per frame; one timer per volume-up press.
- Device check: pending for the operator (a physical button press cannot be automated); steps in Design/Manual-Test-Playbook.md, "Volume-up hold to lock".
