# Video settings (J10 + E11)

**File:** Design/Video-Settings.md
**Description:** Video settings (resolution, frame rate, sound and level, stabilisation, manual exposure held while recording), the Photo / Video switch, the same from every remote, Review's frame-by-frame stepping and "Save this frame as a photo", the always-on logs and the heat warning. Rules shared by iPhone and Android.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
**Created:** 2026-12-30
**Last Updated:** 2026-12-31
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 layout fixes): where the Photo / Video switch sits

Release plan J10 (HIGH, operator 2026-12-30: "the video controls are missing") and E11 (frame-by-frame, best-frame still, manual ISO/shutter in Video). Until now Video was the fifth choice of the Shoot tab's mode row, recorded from the live frames at the photo format's size (at most 1920 px), 30 fps, no sound, Stabilize video on by default.

## What the person sees

- **Photo / Video switch** beside the live picture (camera phone, iPhone/iPad remote, Mac remote; Android phone and browser remote): two icon buttons (camera, video camera; 44 pt each, VoiceOver "Photo" / "Video"). iPhone/iPad/Mac (`PhotoVideoSwitchLayout`, build 13 layout fixes 2026-12-31): stacked in the margin left of the photo, covering nothing; where there is no margin, side by side at the photo's bottom left only while that covers under 4 % of the photo (the drift arrow and a suggestion chip then sit above it); otherwise not shown (Shoot → Mode has Video). The first build (128 x 36 pt at the bottom left) covered 10 % of the 187 x 249 pt photo on a 320 pt phone and lay under the drift arrow (device regression, iPhone 12). Its place is logged on every change (`[PHOTO_VIDEO_PLACE]`). Android keeps its small switch inside the picture's bottom left and lifts the drift arrow over it on a narrow picture. Video picks Video mode; Photo goes back to the photo mode used last (Single if none). Disabled while recording or during a Repeat run. The Shoot tab's mode row is unchanged.
- **Video settings** (Shoot → More… in Video mode, the row "Video  1080p · 30 fps · sound off  ›"; the switch's long press opens it too): Resolution 720p / 1080p / 4K, Frame rate 24 / 25 / 30 / 60 (120 / 240 where a format allows), Sound on/off, Microphone (only when an external one is attached), Stabilisation Off / Standard / Cinematic (only those the camera offers at that size and rate), and a line "About 60 MB a minute · 1 h 40 min fit". Choices the camera cannot do are not offered; a stored choice the camera cannot do falls back (below) and the sheet says what is used.
- **While recording:** REC 0:12 as before, plus a sound level bar beside it when sound is on (green, amber above −12 dBFS, red above −3 dBFS). Settings cannot change while recording.
- **Manual exposure held:** when the person chose manual shutter/ISO, a locked white balance or a locked focus, the recording keeps them: a frame-rate or format change re-applies them, a shutter slower than the frame allows is shortened to 1/fps (said once: "Shutter 1/30 s for 30 fps video"), and while recording the switch back to automatic (Auto exposure, Auto white balance, tap to focus/expose) is refused with "Exposure stays as set while recording" (same for white balance and focus). Manual changes of the value itself are allowed (the person's own choice, no hunting).
- **Heat:** before iOS throttles, a warning: amber "Phone warm: 4K / 60 fps may stop – 1080p 30 is cooler" when heavy settings (4K, more than 30 fps, Cinematic) meet the *fair* state; the existing hot / too hot warnings at *serious* / *critical* gain "video may drop frames". Recording is never stopped by the app for heat (iOS does that at critical).
- **Review:** a video opens with a frame viewer: play/pause, ◀ ▶ one frame, a scrubber, "Frame 12 of 150 · 0:00.40", and **Save this frame as a photo**: the frame at the video's full resolution, upright, saved as a new photo (HEIC on iPhone, JPEG on Android) with the video's setup record (caption and full record) plus "Frame 12 of 150 at 0:00.40 from <video name>", and its location if the video has one.

## Decisions (for the operator to review)

1. **4:3 formats only; the 16:9 video is a centre crop.** The whole app assumes a 3:4 portrait picture: the preview's place, tap mapping, loupe, grid, eyepiece ring, drift arrow, aspect mask, Lucky, the remote stream. Switching to a 16:9 format in Video mode would change all of them. So the camera keeps a 4:3 format (1920×1440 for 720p/1080p, 4032×3024 for 4K on iPhone 12/13) and the video is the centred 16:9 band of it at the format's own pixels (1080p from 1920×1440 is 1:1; 720p is scaled from that band; 4K is 3840×2160 from 4032×3024). The live picture shades what the video leaves out (the aspect-mask look). Cost: **4K at 60 fps and 120/240 fps are not offered on iPhone 12/13** (those exist only as 16:9 formats); offered automatically on a phone that has a 4:3 format reaching them. Revisit if the operator wants 4K60: it needs the 16:9 preview work.
2. **Sound off by default.** A scope on a tripod mostly records wind and handling, and the microphone permission is asked only when someone turns sound on. Mono AAC 128 kb/s.
3. **Stabilisation default Off in Scope, Standard in No scope** (stored as "mode default" until the person chooses). An existing user's old "Stabilize video" switch is read: turned off by them = Off in both modes; left on (the old default) = the mode default. The old switch stays on the remote link (`stabilizeVideo`) for older remotes and maps to Standard / Off.
4. **Bitrate set explicitly** from Apple's own sizes (HEVC 0.129 bits per pixel per frame, 1080p 30 = 8 Mb/s, 60 MB a minute; H.264 twice that), so the logged estimate is what the file gets.
5. **Frame rate kept exact**: min and max frame duration both 1/fps while in Video mode; the power saver's 15 fps cap never applies in Video mode (it already did not while recording).
6. **Save this frame:** the frame is taken from the file with zero tolerance (the exact frame shown), not from the screen.
7. **Remote:** the settings travel as one value (`videoSettings`) with the camera phone's offered choices (`videoOffered`) and the level (`audioLevel`, dBFS, 5 a second while recording); older camera phones don't send them and the remote hides the switch and the row.

## Rules (shared, `VideoSettings.swift` ↔ `VideoSettings.kt`)

- Candidates: the camera's formats with 4:3 shape and at least 24 fps. Resolution offered when some candidate holds the 16:9 crop at its own pixels (width ≥ 1280/1920/3840 and height ≥ 720/1080/2160).
- Choice: the setting's resolution, else the next smaller one; the setting's frame rate, else the fastest offered under it; the setting's stabilisation, else one step weaker (Cinematic → Standard → Off). Among the formats left: the smallest that holds the crop, then not binned, then full range, then the lowest top frame rate that reaches the rate. The video is the format's full-width 16:9 band, scaled to the resolution when larger (4K: 4032×2268 → 3840×2160). Every fallback is logged with its reason.
- Crop: centred, even numbers. Bitrate: width × height × fps × bpp (above 30 fps: 30 × √(fps/30) × 1.2). Minutes that fit keep 500 MB free.
- Slowest shutter while recording: 1/fps. Heat advice: fair + heavy → warm warning; serious → hot; critical → critical. Lighter suggestion: 1080p, ≤ 30 fps, Cinematic → Standard.
- Frame stepping: frame n starts at n/fps; seeks go to (n + 0.5)/fps; steps clamp to the first and last frame.

## Logs (always on)

- `video settings [VIDEO_SETTINGS]: 1080p 30 fps, sound off, stabilisation Off (mode default), from <source>`
- `video format [VIDEO_FORMAT]: 1080p 30 fps from 1920x1440 (format's fps 1-60, binned no, full range yes), crop 1920x1080 at 0,180, stabilisation Off, HEVC ~8.0 Mb/s (60 MB/min), sound off; fallbacks: none`
- `video exposure held [VIDEO_EXPOSURE]: manual 1/60 s ISO 200, white balance locked 4800 K, focus locked 0.92` at record start, and `... refused: Auto exposure while recording`.
- `video audio [VIDEO_AUDIO]: microphone <name>, 48000 Hz 1 ch, AAC 128 kb/s` and per second while recording `level avg -32 dBFS peak -18 dBFS`.
- `recording finished: ... frames N, dropped D (x %), thermal fair -> serious, file 1920x1080 30.0 fps HEVC, audio yes`.
- `video heat [VIDEO_HEAT]: thermal fair with 4K 30 fps: warned (lighter: 1080p 30 fps)`.
- Review: `review: video frame 12 of 150 · 0:00.40 (step +1)`, `review: frame saved <ref>: 1920x1080 from <video>, setup record N fields, T ms`.

## Checks

- Mac: `Tools/VideoSettings/VideoSettingsCheck` (format choice and fallbacks on iPhone 12/13-like format lists, crop, bitrate, minutes, shutter clamp, heat advice, frame stepping, decoding of old/unknown values, the default stabilisation).
- Android: JVM `VideoSettingsTest` (the same cases).
- Device: `Tools/DeviceTests/videosettings.sh` records 5 s at 1080p 30 fps sound off and at 720p 60 fps (or the fastest offered) sound on, pulls each clip's facts from the app's log and checks dimensions, frame rate and the audio track; deletes only its own clips; puts the settings back as found.
- Layout: the switch and the settings sheet at 320 × 693 pt in English and Czech (layout matrix).

## As built (iPhone, iPad, Mac)

- `VideoSettings.swift` (rules), `VideoAudio.swift` (microphone input and level from the audio connection's own channel levels, no per-sample work), `VideoRecorder.swift` (plan: 16:9 band, size, fps, bitrate, AAC; frames passed straight to the encoder when nothing changes them), `VideoSettingsViews.swift` (switch, row, sheet, level bar), `VideoSettingsTest.swift` (the in-app device test), CameraModel's "Video settings" section (format per setting, settings carried over a format change, frame rate, held manual settings, heat, the recording plan and finished line).
- The format change keeps what the person set: before the switch the device's exposure mode, duration, ISO, bias, white balance mode and gains, focus mode and lens position and zoom are read; after it they are put back (custom exposure clamped to the new format and to 1/fps; custom gains only where the camera takes them). Leaving Video mode sets the `.photo` preset again, so photos always come from the photo format (ScopeModeCheck now allows exactly one forced format, Video mode's).
- Remote link: `setVideoSettings`, `setPhotoVideo`; state `videoSettings`, `videoOffered`, `audioLevel`, `videoCrop`. Both new commands are refused while mounting (MountingRules).
- Review (E11): `DigiScope/Review/ReviewVideoView.swift` and `VideoFrameRecord.swift`, see `Design/Review-And-Editing.md` → Videos in Review; Mac check `VideoFrameCheck`.
- Per-frame cost: unchanged when the video needs no crop or adjusting (passed through); otherwise one Core Image crop/scale render per frame on the GPU (as before, now at the chosen size). The level meter reads two floats per audio buffer. Format choice runs only on a mode or settings change.

## Not done / later

- 4K 60 and high frame rates on phones without such 4:3 formats (decision 1).
- Android: see `android/PARITY.md` for what differs.
