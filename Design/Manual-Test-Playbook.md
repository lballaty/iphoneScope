# justScope Manual Test Playbook

**File:** Design/Manual-Test-Playbook.md
**Description:** A hands-on checklist of every user-facing feature of justScope as it is in the code on 2026-12-17 (branch feat/photonaming): camera phone, remote iPhone, remote iPad and Mac. Walk through it and tick each item off. Items that a device test also covers are marked "(also automated: …)".
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
**Created:** 2026-12-17
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6): G3b volume-up hold to lock. Before that, Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fsdragfix): F3b step 7, the 1/15 s cap, manual up/down going on with the shutter, sensitivity and response. Before that, Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures): F3b full-screen drags for brightness and shutter speed. Before that, Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): G15 Lucky targets Whole picture / Small bright object. Before that, Claude Opus 5.5 (iphonescope lead-f11abb worker, morecardoverlay): E4b, the More card slides out over the picture, which keeps its size. Before that, Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes): holds on the picture, last photo, Settings, quick choice and ⋯ (F6); themes (F7). Before that, Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the More card's size on every platform (E4b). Before that, Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold): Review select mode, delete several, search and filter (M9–M9d); holds in the panel (F5) and on a Review photo (M9e). Before that, Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): Fit to eyepiece always shown, kept while zoomed in, 60× (F4); loupe frame and label (C5). Earlier: Claude Opus 5.5 (iphonescope-worker-stabilize session): defects L4b and M2b fixed; L5 known limit; 2026-12-18 pinch to zoom and focus (F2, F3), Scope focus assistant name and its Sound/Vibrate buttons (C8)

---

## How to read this playbook

- Each item starts with a box to tick, then a short name and the device(s) to use:
  - **Camera phone**: the iPhone on the scope (iPhone 13; the iPhone 12 can stand in).
  - **Remote iPhone**: a second iPhone set to be the remote.
  - **Remote iPad**: the iPad Pro or the M4 iPad Air. An iPad is always the remote.
  - **Mac**: the Mac version, which is for reviewing and editing photos only.
- Do the numbered steps in order, one action each. "Expect" says what you should see.
- Controls are named by what is on the screen. "The ⋯ menu" is the round button with three dots at the top right.
- The five tabs above the shutter are **Focus**, **Expo**, **Colour**, **Zoom** and **Shoot**.
- If something does not match "Expect", note the time and use **Send diagnostics** (last section) before you carry on.

---

## Before you start

- [ ] **Install the same build everywhere** (all devices)
  1. Install the build under test on the camera phone, the remote iPhone, the iPad(s) and the Mac.
  2. On each device, open justScope.
  3. Open the ⋯ menu and choose **About justScope** (on the Mac: the **justScope** menu, then **About justScope**).
  - Expect: every device shows the same **Version**, **Build** and **Built** date. Different builds can refuse to talk to each other.

- [ ] **Have the devices ready** (all devices)
  1. Charge every device above 50 %.
  2. Turn on Wi-Fi and Bluetooth on the camera phone and the remote.
  3. Keep the camera phone and the remote within a few metres of each other.
  - Expect: nothing yet. A shared Wi-Fi network makes connecting faster, but it is not needed.

- [ ] **Know the permission questions** (camera phone, remote)
  - The first time, iOS asks for:
    - **Camera** (camera phone only);
    - **Local Network** (both: needed to find each other);
    - **Photos, add only** (wherever photos are saved);
    - **Photos, full or limited access** (when photos are sorted into albums, and for Review);
    - **Location** (camera phone, only after you switch on "Record location and direction").
  - Answer **Allow** unless an item tells you otherwise. To test a refusal, change it later in the iOS **Settings** app, under **justScope**.

- [ ] **Use a session name for your own test photos** (camera phone or remote)
  1. Open the ⋯ menu.
  2. Tap **Save photos on: …**.
  3. In **Session name**, type something like `Manual test 17 Dec`.
  4. Tap **Done**.
  - Expect: your photos go to an album called "justScope – Manual test 17 Dec". When you are finished, delete that album's photos in the Photos app.

- [ ] **Clean up photos from automated runs** (camera phone, remote)
  1. Open the Photos app.
  2. Open the album **justScope Tests**.
  - Expect: every photo there is named starting with `TEST_justScope_`. These come only from automated device tests and can all be deleted. Your own photos are never named TEST_.

- [ ] **Note the phone's settings before you start** (camera phone)
  - Take a screenshot of each of the five tabs, so you can put things back afterwards. Many items below change saved settings, and the app keeps every setting when it is closed.

- [ ] **Turn on Display Zoom for one pass** (camera phone or remote iPhone)
  1. Open iOS **Settings**.
  2. Tap **Display & Brightness**.
  3. Tap **Display Zoom**.
  4. Choose **Larger Text**.
  - Expect: after the phone restarts justScope, every button, tab and label still fits on screen, and nothing overlaps the photo. The owner's phones use this setting, so do at least the smoke run like this.

---

## 15-minute smoke run

Do this first on every new build. If any step fails, stop and send diagnostics.

- [ ] **S1. Camera opens** (camera phone)
  1. Open justScope.
  - Expect: the live picture appears within a few seconds. The badges **AF**, **AE** and **WB** sit at the top left; the tabs and the round white shutter are below the picture.

- [ ] **S2. Remote connects** (remote iPad)
  1. Open justScope on the iPad.
  - Expect: "Looking for a phone in Camera mode…", then "Connecting to …", then the live picture with "Camera: <phone name>" in green at the top left. A green antenna icon appears on the camera phone. Usually within 5 seconds; up to about 40 seconds without shared Wi-Fi. (also automated: link.sh)

- [ ] **S3. One photo from each side** (camera phone, remote iPad)
  1. On the camera phone, tap **Shoot**.
  2. Tap **Single**.
  3. Tap the shutter.
  4. On the iPad, tap the shutter.
  - Expect: two photos are taken. A small yellow number on the shutter counts photos still being saved and disappears. (also automated: regression.sh)

- [ ] **S4. Focus and loupe** (remote iPad)
  1. Tap the magnifying-glass button in the top bar.
  2. Drag the enlarged picture a little.
  3. Tap inside it.
  - Expect: the picture is enlarged 4 times, a small map in the bottom left corner shows where you are, and a yellow box marks where focus was set. (also automated: loupe.sh)

- [ ] **S5. Exposure** (camera phone)
  1. Tap **Expo**.
  2. Move the **EV** slider to +1.
  3. Tap **EV 0**.
  - Expect: the picture brightens, then returns to normal. The remote's slider follows within about a second.

- [ ] **S6. Burst** (remote iPad)
  1. Tap **Shoot**.
  2. Tap **Burst**.
  3. Tap the shutter.
  - Expect: the shutter counts the shots; the sharpest 3 of 10 are saved by default.

- [ ] **S7. Video** (remote iPad)
  1. Tap **Video**.
  2. Tap the red shutter.
  3. Wait 5 seconds.
  4. Tap the shutter again.
  - Expect: "● REC 0:05"-style timer while recording; one video is saved.

- [ ] **S8. Save photos on** (remote iPad)
  1. Open the ⋯ menu.
  2. Tap **Save photos on: …**.
  3. Choose **Both**.
  4. Tap **Done**.
  5. Tap **Single**, then the shutter.
  - Expect: the photo is in Photos on the camera phone and on the iPad. (also automated: transfer.sh)

- [ ] **S9. Review** (remote iPad)
  1. Tap the photo button to the right of the shutter.
  - Expect: the **Review** screen opens with the new photo in the grid.

- [ ] **S10. Diagnostics** (remote iPad)
  1. Open the ⋯ menu.
  2. Tap **Send diagnostics**.
  3. Type "smoke run".
  4. Tap **Send**.
  - Expect: "Getting the camera phone's log…", then a Mail message (or a share sheet) with a file attached. You may cancel it.

- [ ] **S11. Put things back** (camera phone)
  1. Set **Save photos on** back to what you use.
  2. Turn the loupe off.

---

## A. Starting up, roles and connecting

- [ ] **A1. Camera permission refused** (camera phone)
  1. In iOS Settings, under justScope, switch **Camera** off.
  2. Open justScope.
  - Expect: "Camera access is off. Turn it on in Settings → justScope." Switch it back on afterwards.

- [ ] **A2. iPad is always the remote** (remote iPad)
  1. Open justScope on the iPad.
  2. Open the ⋯ menu.
  - Expect: no camera permission question ever appears on the iPad, and the menu has no "Use this phone as camera".

- [ ] **A3. Switch an iPhone to remote and back** (remote iPhone)
  1. On the second iPhone, open the ⋯ menu.
  2. Tap **Use this phone as remote**.
  3. Wait for the remote screen.
  4. Open the ⋯ menu.
  5. Tap **Use this phone as camera**.
  - Expect: the screen changes between camera and remote. The choice is kept after closing and reopening the app.

- [ ] **A4. Waiting for a camera** (remote iPhone or iPad)
  1. Close justScope on the camera phone.
  2. Open justScope on the remote.
  - Expect: "Looking for a phone in Camera mode…" with advice to keep the devices close with Wi-Fi and Bluetooth on. The top shows "justScope Remote". **Settings**, full screen and the loupe button are greyed out.

- [ ] **A5. Connecting without shared Wi-Fi** (camera phone, remote)
  1. Turn Wi-Fi off on both devices, leaving Bluetooth on.
  2. Open justScope on both.
  - Expect: "Connecting to <name>…", with "attempt 2", "attempt 3" if it retries, and the note that it can take a few seconds. It connects. Turn Wi-Fi back on afterwards. (also automated: link.sh)

- [ ] **A6. Connection lost and back** (camera phone, remote)
  1. With both connected, close justScope on the camera phone.
  2. Wait 10 seconds.
  3. Open it again.
  - Expect: the remote goes back to "Looking for…", then reconnects by itself. The loupe position chosen on the remote is kept. (also automated: loupe.sh)

- [ ] **A7. Two remotes, one camera** (camera phone, remote iPhone, remote iPad)
  1. Connect the iPad to the camera phone.
  2. Open justScope on the remote iPhone.
  - Expect: the iPhone says the camera phone is connected to another remote (it names the iPad), and suggests closing justScope there or switching it to camera.

- [ ] **A8. Different versions** (camera phone, remote)
  - Only when an older build is to hand: install it on one device and connect.
  - Expect: "Connected to …, but it runs a different version of justScope. Update justScope on both devices." The camera phone shows a message about the remote too.

- [ ] **A9. Settings kept after closing** (camera phone)
  1. Change the zoom, the EV and the tab.
  2. Close justScope fully (swipe it away).
  3. Open it again.
  - Expect: the same zoom, EV and tab. Also after restarting the phone and after installing a newer build. (also automated: settings.sh)

---

## B. Screen layout, top bar and ⋯ menu

- [ ] **B1. Status badges** (camera phone, remote)
  1. Tap **AF centre** on the **Focus** tab.
  2. Tap **Lock AE** on the **Expo** tab.
  3. Tap **Lock** on **Colour** → **White balance**.
  - Expect: **AF**, **AE** and **WB** each turn yellow. With manual exposure, **AE** reads **M**. On the remote, the badges also show the shutter time, ISO and colour temperature.

- [ ] **B2. Grid** (camera phone, remote)
  1. Open the ⋯ menu.
  2. Switch **Grid** off, then on.
  - Expect: thirds lines and a small centre cross over the photo, only within the photo.

- [ ] **B3. Exposure warnings** (camera phone, remote)
  1. Open the ⋯ menu.
  2. Switch **Exposure warnings** on.
  3. Point at something bright.
  - Expect: a small histogram at the top right with "Blown x %", and the over-bright areas marked on the picture. Switching it off removes both.

- [ ] **B4. Night mode (red)** (camera phone, remote)
  1. Open the ⋯ menu.
  2. Switch **Night mode (red)** on.
  - Expect: the whole screen turns red-on-black, on both devices (it follows from either side). Sheets such as Settings are red too.

- [ ] **B5. Bright view (screen only)** (camera phone, remote)
  1. Open the ⋯ menu.
  2. Open **Bright view (screen only)**.
  3. Choose **+2 stops**.
  - Expect: the live picture brightens, photos do not. A yellow sun chip "Bright +2" appears; tapping it turns Bright view off. The menu offers Off and +1 to +4.

- [ ] **B6. Camera phone screen off** (camera phone)
  1. Open the ⋯ menu.
  2. Tap **Screen off (tap to show)**.
  3. Tap the black screen.
  - Expect: "Screen off to save battery. Tap to show." The camera keeps working (the remote still sees the picture). A tap brings the screen back.

- [ ] **B7. Camera phone screen off from the remote** (remote)
  1. Open the ⋯ menu.
  2. Switch **Camera phone screen off** on.
  3. Switch it off again.
  - Expect: the camera phone's screen goes black and comes back. The remote keeps its live picture.

- [ ] **B8. Full screen** (camera phone, remote)
  1. Tap the button with two diagonal arrows in the top bar.
  2. Tap the button with inward arrows at the bottom left.
  - Expect: the picture fills the screen, with round buttons along the bottom: leave full screen, loupe, the wand (when a picture adjustment is set), peaking, and the shutter. Warnings show as small icons at the top left. The second tap brings back the panel.

- [ ] **B9. ⋯ menu contents** (camera phone)
  1. Open the ⋯ menu.
  - Expect: **Grid**, **Exposure warnings**, **Night mode (red)**, **Bright view (screen only)**, **Save photos on: …**, **Screen off (tap to show)**, **Send diagnostics**, **View the log**, **Use this phone as remote**, **About justScope**.

- [ ] **B10. ⋯ menu contents** (remote iPhone, remote iPad)
  1. Open the ⋯ menu while connected.
  - Expect: **Grid**, **Exposure warnings**, **Night mode (red)**, **Bright view (screen only)**, **Camera phone screen off**, **Save photos on: …**, **Send diagnostics**, **View the log**, **Use this phone as camera** (iPhone only), **About justScope**. Without a connection, Bright view, Camera phone screen off and Save photos on are not offered.

- [ ] **B11. iPad sideways and upright** (remote iPad)
  1. Hold the iPad sideways.
  2. Turn it upright.
  - Expect: sideways, the picture is on the left and the controls in a column on the right; upright, the controls are below the picture at a readable width. (also automated: ui-tests.sh)

- [ ] **B12. Taps beside the photo do nothing** (camera phone)
  1. Tap the black margin beside the photo.
  - Expect: no focus box and no change.

---

## C. Focus, peaking, loupe and the scope focus helper

- [ ] **C1. Focus slider and steps** (camera phone, remote)
  1. Tap **Focus**.
  2. Drag the **Focus** slider.
  3. Tap **−** twice.
  4. Tap **+** twice.
  5. Tap **∞**.
  - Expect: the number beside the slider changes with each step (−/+ move the lens one real step); ∞ goes to infinity. **AF** turns yellow (focus held). (also automated: controls.sh)

- [ ] **C2. AF centre and Auto** (camera phone, remote)
  1. Tap **AF centre**.
  2. Tap **Auto**.
  - Expect: AF centre focuses on the middle and holds it (AF yellow). In dim light it may take long; after about 12 seconds the app holds focus where it is and says so. Auto lets the camera focus by itself again. (also automated: af-hang.sh)

- [ ] **C3. Tap on the picture** (camera phone, remote)
  1. Tap **Focus + expo** next to "Tap".
  2. Tap something on the picture.
  3. Choose **Focus**, tap the picture again.
  4. Choose **Expo**, tap the picture again.
  - Expect: a yellow square where you tapped. Focus + expo sets both; Focus sets only focus; Expo only brightness. A tapped focus stays put. (also automated: controls.sh)

- [ ] **C4. Focus peaking** (camera phone, remote)
  1. Tap **Peaking** on the Focus tab.
  2. Point at a sharp edge.
  3. Turn the focus a little.
  - Expect: the sharpest edges are outlined in red (in night mode, a different rim colour); the text says it is for the view only. Photos are not marked. Peaking also works inside the loupe and from the full-screen peaking button. (also automated: peaking.sh)

- [ ] **C5. Loupe** (camera phone)
  1. Tap the magnifying-glass button in the top bar.
  2. Drag the enlarged picture.
  3. Double-tap it.
  4. Tap a spot inside it.
  5. Switch to another tab and back.
  - Expect: 4× enlargement, with a yellow frame round the picture and a small yellow **Loupe 4×** label just above the small map at the bottom left, so it is clear this is not the whole picture; the map shows the area; drag moves it; double-tap centres it; a tap focuses there. The loupe and its place are kept across tabs and after relaunching. Every other button still responds while it is on. On a 320-point-wide phone (Display Zoom) the label stays inside the picture. (also automated: loupe.sh)

- [ ] **C6. Loupe from the remote** (remote)
  1. Tap the magnifying-glass button.
  2. Drag, double-tap and tap as in C5.
  - Expect: the same as C5, using the camera's full-resolution crop. The camera phone's own loupe is not changed. (also automated: loupe.sh)

- [ ] **C7. Focus aid badge in the loupe** (camera phone, remote)
  1. With the loupe on, turn the focus slowly.
  2. Tap the small badge at the bottom right of the picture.
  - Expect: the badge shows a sharpness reading and marks when you are at the best so far; tapping it starts the best value again.

- [ ] **C8. Scope focus assistant** (camera phone, remote)
  1. On the Focus tab, tap **Scope focus assistant**.
  2. Turn the scope's own focus knob slowly.
  3. Tap the **Sound** button (speaker icon).
  4. Tap the **Vibrate** button (phone icon).
  5. Tap **Done**.
  - Expect: the loupe turns on and its button is greyed out; a strip over the bottom of the photo shows a sharpness bar and a hint: "Turn the focus slowly", "Sharper – keep turning", "Getting worse – turn the other way", "Past best – turn back", "At best – stop here". Sound and Vibrate are buttons with their own name and icon, lit when on, so it is clear which is which; sound and vibration follow the hint. The photo does not move or shrink. Done ends it. (also automated: focushelper.sh)

- [ ] **C9. Scope focus helper ends when leaving** (remote)
  1. Start **Scope focus assistant** on the remote.
  2. Go to the iPad's home screen.
  3. Come back.
  - Expect: the helper has stopped.

---

## D. Exposure (Expo tab)

- [ ] **D1. EV and the reading** (camera phone, remote)
  1. Tap **Expo**.
  2. Make sure **Auto** is selected.
  3. Move **EV** to −2, then +2.
  4. Tap **EV 0**.
  - Expect: the picture darkens and brightens; the line below shows the shutter time and ISO the camera chose. (also automated: controls.sh)

- [ ] **D2. Lock AE** (camera phone, remote)
  1. Tap **Lock AE**.
  2. Point somewhere much brighter.
  3. Tap **Unlock AE**.
  - Expect: while locked, brightness does not adjust and AE is yellow.

- [ ] **D3. Slowest auto shutter** (camera phone, remote)
  1. Next to "Slowest", tap **1/500**.
  2. Point at something dim.
  3. Tap **Any**.
  - Expect: with 1/500 the shutter never goes slower than 1/500 (ISO rises instead). Choices: Any, 1/250, 1/500, 1/1000. (also automated: fastshoot.sh)

- [ ] **D4. Manual exposure** (camera phone, remote)
  1. Tap **Manual**.
  2. Move **Shutter**.
  3. Move **ISO**.
  4. Tap **Auto**.
  - Expect: the badge reads **M**; shutter and ISO change the picture directly. Auto hands control back. (also automated: controls.sh)

- [ ] **D5. "Darker than the meter" warning** (camera phone, remote)
  1. In **Manual**, set a very short shutter and the lowest ISO.
  2. Wait a few seconds.
  - Expect: a warning "Manual exposure is N stops darker than the meter" (or "Locked exposure…" after a lock). Tapping it shows tips; it can be dismissed. (also automated: picture-checks.sh)

- [ ] **D6. "Picture very dark" and "Live picture slow"** (camera phone, remote)
  1. Cover the lens, or set a very dark manual exposure.
  2. Then set a long shutter (1/4 s or longer).
  - Expect: "Picture very dark – …" with tips, and with the long shutter a note that the live picture is slow, saying photos are not affected. (also automated: picture-checks.sh)

---

## E. Colour, picture adjustments and the Enhanced view

- [ ] **E1. White balance Auto, Lock, Manual** (camera phone, remote)
  1. Tap **Colour**.
  2. Tap **White balance** (top).
  3. Tap **Lock**.
  4. Tap **Manual**.
  - Expect: the line reads "Measured: …K, tint …" for Auto/Lock and "Set: …K" for Manual. Choosing Manual opens the **More colour settings** card. (also automated: controls.sh)

- [ ] **E2. Temperature and tint** (camera phone, remote)
  1. In the More card, move **Temp**.
  2. Move **Tint**.
  3. Tap **Done**.
  - Expect: colours change. With Auto or Lock, these sliders are greyed out with "choose Manual to set these". A yellow dot on **More…** shows something there is not at its default.

- [ ] **E3. Haze** (camera phone, remote)
  1. Tap **Picture** (top of the Colour tab).
  2. Tap **Low**, then **High**, then **Off**.
  - Expect: distant, hazy subjects gain contrast. Saved photos get the same.

- [ ] **E4. Detail, edge protection, contrast, shadows, highlights** (camera phone, remote)
  1. Tap **More…**.
  2. Move **Detail** up.
  3. Move **Edge protection** from **Off** up.
  4. Move **Contrast**, **Shadows**, **Highlights**.
  5. Tap **Done**.
  - Expect: the summary line "Detail … · Contrast … · Shadows … · Highlights …" follows. Edge protection reduces bright halos around edges when Detail is high. Saved photos carry the adjustments.

- [ ] **E4b. The More card's size and place** (camera phone, remote iPhone, remote iPad upright and sideways, Mac, Android phone and tablet, browser remote; defects 2026-12-25 on the iPad Pro 12.9: "compressed into a tiny window that scrolls", and 2026-12-29 on the iPhone 13 with Display Zoom: "it reduces the display image too tiny, which is useless of course")
  1. On the **Colour** tab, tap **More…**.
  2. Move **Contrast** and watch the picture.
  3. Tap the picture above the card. Open the card again and swipe down on its top. Open it again and tap **Done**.
  4. Do the same on the **Shoot** tab and on the **Focus** tab.
  - Expect, every iPhone, the iPad upright and a small Mac window: the card slides up from the bottom, over the controls and the lower part of the picture, with a small handle at its top. The picture keeps its size and place the whole time; most of it stays visible, so the effect of a colour change can be seen. The card is the panel colour, slightly see-through. A tap on the picture, a swipe down on the card's top, or **Done** closes it; the tap that closes it does not also focus.
  - Expect, iPad sideways and a wide Mac window: the card grows down the controls column on the right; the picture does not change.
  - Expect, iPad and Mac: every setting in the card shows at once, with no scrolling. On a small iPhone screen (Display Zoom) the Colour card may scroll a little inside the card: its last setting is **Highlights**.
  - Expect, Android: the same as the iPhone on a phone; on a tablet the card shows everything without scrolling. **Done** is visible in Czech at 320 dp.
  - Expect, browser remote (Edge): **More…** opens a panel the full height of the window, over the controls column on a wide screen; the picture does not move or change size. It never sits in a small box that scrolls.
  - (also automated: Tools/DeviceTests/morecard.sh, Tools/run-mac-checks.sh MoreCardSizingCheck, Android MoreCardSizingTest and emulator_ui_test.py --only more-card, android/tools/remote_morecard_check.py)

- [ ] **E5. Enhanced view chip (wand)** (camera phone, remote)
  1. With any picture adjustment set, tap the small wand button below the photo.
  2. Tap it again.
  - Expect: the live view switches between the adjusted picture and the original, on both devices at once. Photos always keep the adjustments.

- [ ] **E6. Enhanced view paused when hot** (camera phone)
  - Observe only, when the phone gets hot (long session in the sun).
  - Expect: the wand turns grey with a small orange thermometer; a warning says the Enhanced view is off to cool the phone and photos are still enhanced. It comes back by itself once cooled.

---

## F. Zoom

- [ ] **F1. Zoom slider and presets** (camera phone, remote)
  1. Tap **Zoom**.
  2. Drag the slider.
  3. Tap **1×**, **1.5×**, **2×**, **3×**, **4×** in turn.
  - Expect: the picture zooms; the number shows e.g. "2.0×". (also automated: controls.sh)

- [ ] **F2. Pinch to zoom with two fingers** (camera phone, remote)
  1. Put two fingers on the live picture and spread them apart.
  2. Pinch them together.
  - Expect: the picture zooms in as the fingers spread and out as they close, like the Camera app; the Zoom slider follows. Single taps still focus. (also automated: pinch.sh, camera phone)

- [ ] **F3. Pinch to focus with three fingers** (camera phone, remote)
  1. Open the Focus tab, so you can see the Focus slider.
  2. Put three fingers on the live picture and spread them apart slowly.
  3. Pinch them together slowly.
  4. Start a two-finger pinch, then add a third finger.
  - Expect: spreading focuses farther and pinching focuses nearer, in fine steps; the Focus slider follows. Adding the third finger switches from zoom to focus. While the scope focus assistant runs, a three-finger pinch does nothing (the assistant holds the lens). On the iPad, check that iPadOS does not show its copy/paste bar for the three-finger pinch.

- [ ] **F3b. Full screen: drag for brightness and shutter speed** (camera phone, iPhone/iPad/Mac remote, Android)
  1. Open full screen. The first time, a tip says to drag up or down for brightness and sideways for shutter speed.
  2. Put one finger in the middle of the picture and drag slowly up, then down.
  3. Lift, then drag slowly to the right, then to the left.
  4. Tap the picture with two fingers.
  5. Turn the loupe on and drag on the picture; then drag in the strip above or below the picture (iPhone).
  6. Pinch with two fingers, tap to focus, and hold the picture.
  7. Drag far to the left, then (now in manual exposure) drag up and down again, all the way to the top and bottom.
  - Expect: up makes the picture brighter and a large "EV +0.3 … +3.0" shows; down darker. About three finger-widths (180 pt) up takes EV 0 to +3. Sideways shows "1/500 s · ISO 400": right is a faster shutter with a higher ISO, the brightness about the same until ISO reaches its limit; about one screen width covers 1/8000 to 1/15 s. Far left stops at 1/15 s and a small line under the readout says it is the slowest while dragging (so the live picture keeps moving). After a sideways drag, up and down still change the brightness: ISO first, then the shutter once ISO is at its end; at the very end a line says "Brightest/Darkest this drag can go". The readout follows the finger with no delay; the picture follows within about half a second. The readout fades about a second after lifting. The two-finger tap sets exposure back to automatic. With the loupe on, a drag on the picture moves the loupe; in the strip it sets exposure. Pinch, tap and hold work as before; a drag that starts at a screen edge or on the full-screen buttons does nothing. In No scope on an iPhone 13, sideways may say "Shutter limit 1/500" (that camera takes no fixed shutter speed). The log has one "full-screen … drag began" and one "… ended: from → to" line per drag, the latter with the finger's track ("at lift" = "translation used"), and one "exposure response … [EXPOSURE_RESPONSE]" line per drag with the camera's times. (also automated: Tools/DeviceTests/fsdrag.sh)

- [ ] **F4. Eyepiece ring: Fit to eyepiece and metering on the picture only** (camera phone on the scope, remote)
  1. Without the scope: use the app indoors for a few minutes, then tap **Fit to eyepiece** in the Zoom tab.
  - Expect: the button is there and reads **Fit to eyepiece** (no number); the tap shows "No eyepiece ring seen" and the zoom stays; the picture's brightness is as before.
  2. On the scope at 20×, phone zoom 1×, Expo on Auto: open the Zoom tab.
  - Expect: the button reads **Fit to eyepiece (n×)** while the black ring is visible; the picture inside the ring is not overexposed (the black edge no longer brightens it).
  3. Tap **Fit to eyepiece**.
  - Expect: the zoom changes to the number shown and no black corner is left; the button keeps the same number (the ring is remembered while zoomed in) and tapping it again changes nothing.
  4. At 60× (the round picture is larger than the screen's width, its edges cut by the frame), zoom 1×.
  - Expect: the button still shows a number (about 2×); tapping it leaves no black corner.
  5. Turn the phone a little clockwise in the adapter, zoom back to 1×.
  - Expect: black on the left and the hint "Black on the left: turn the phone a little anticlockwise"; the fit zoom is larger. Slide the phone in the adapter: "Black at the top (bottom): slide the phone in the adapter".
  - Expect, if the finder loses the circle while you turn: within about 3 seconds the number goes from the button and a tap says "No eyepiece ring seen" until the circle is found again.
  6. On the remote: the same button (also without a ring), and it zooms the camera phone.
  - Details and the measurements to record: Design/Scope-Ring-Light-And-Presets-Test-Plan.md.

- [ ] **F5. Press and hold in the panel** (camera phone, and the same from the remote; at 320 pt and in Czech)
  1. On the **Focus** tab set Manual focus; on **Expo** lock AE and set EV +1; on **Colour** choose Manual white balance and move Contrast.
  2. Press and hold the **Expo** tab for half a second.
  3. Press and hold the **Focus** tab, then the **Colour** tab.
  4. Move EV again; press and hold the word **EV** beside its slider. Do the same with **Contrast** and **Temp**.
  5. On the **Zoom** tab, press and hold **1×**.
  6. Press and hold the **Zoom** and **Shoot** tabs.
  7. Repeat 1–5 on the remote.
  - Expect: a tip shows once per kind of hold ("Tip: hold a tab to set it back to automatic.", the slider's, 1×'s), never again. Each hold gives a light tick you can feel and does not switch tabs or set 1×. Expo: AE unlocked, Auto, EV 0, Slowest Any, "Exposure set to automatic". Focus: continuous AF (scope focus helper off), "Focus set to automatic". Colour: WB Auto, picture adjustments 0, "Colour set to automatic". A slider's name: that slider back to its default, "Back to default". 1×: Fit to eyepiece ("No eyepiece ring seen" without a ring). Zoom and Shoot tabs: nothing. From the remote, the camera phone changes the same way. VoiceOver: tabs offer "Set to automatic", slider names "Back to default", 1× "Fit to eyepiece". The log has "hold.tab", "hold.slider", "hold.zoomOne" lines.

- [ ] **F6. Press and hold on the screen** (camera phone, then the same on the remote; at 320 pt and in Czech)
  1. With the loupe off, press and hold a bright part of the live picture for half a second.
  2. Tap the picture once.
  3. Set Manual focus (Focus tab), then hold the picture again. Then set Manual exposure too and hold again. Set both back to Auto.
  4. Try a two-finger pinch on the picture, and a plain tap, right after a hold.
  5. Press and hold the photo symbol (or thumbnail) next to the shutter. Choose **Flag**; hold again and choose **Reject**; hold again and choose **Share**, then close the share sheet.
  6. Take a test photo. Hold the photo symbol again and choose **Delete…**; answer iOS's question with **Delete**.
  7. Press and hold the **Settings** button (top bar).
  8. Tap the Settings button; choose **Pin or unpin…** and pin one item; open it again and unpin it.
  9. Press and hold **⋯**. Then press and hold it again.
  - Expect: 1: a light tick, a yellow "AE/AF LOCK" label at the top of the picture and "AE/AF lock: focus and exposure locked here"; the picture stops refocusing. 2: the label goes and the tap focuses as before. 3: manual focus gives "AE LOCK" and "… focus is manual"; both manual gives no label and "Focus and exposure are both manual – nothing to lock". 4: pinch zooms; a tap after the hold focuses (only the hold's own release is ignored). 5: the menu is titled with the photo's name; Flag shows "Flagged …" (a heart in Photos); Reject "Rejected …"; Share opens the share sheet with the photo. 6: iOS asks before deleting; afterwards the photo is in Photos → Recently Deleted. 7: the full Settings screen opens directly (no quick choice). 8: "Pinned: …" / "Unpinned: …"; at five pinned, "Up to 5 can be pinned". 9: Night (red) on, "Night on"; the second hold back, "Night off" — **check that the ⋯ menu does not also open** (a known risk on iOS: menus open as the finger comes down). On the remote: the same holds act on the camera phone (its label shows on both screens; Delete asks on the remote, then iOS asks on the camera phone; Share on the remote shares the remote's copy of the last photo). VoiceOver: the picture offers "Lock focus and exposure", the photo slot "Delete, flag, reject or share", Settings "All settings", ⋯ "Night on or off". Each tip shows once. The log has "hold.livePicture", "hold.lastPhoto", "hold.settings", "hold.quickPin", "hold.more" lines.
  - With the loupe on, the picture takes no hold (the loupe's own drag, tap and double-tap are unchanged).
  - Automated: Tools/DeviceTests/holds-themes.sh (picture lock and tap, ⋯ hold without the menu, last-photo menu closed with Cancel; never deletes).

- [ ] **F7. Themes** (camera phone with a remote connected; at 320 pt, in Czech too)
  1. Open **⋯ → Appearance…**. Tap **High contrast**, then **Daylight**, then **Standard**.
  2. Tap **Night**. Then press and hold **⋯** twice.
  3. Tap **New theme**. Name it, tap the dark blue swatch under **Action**, and tap **Save**.
  4. Choose a lighter Action swatch and tap **Save**.
  5. Touch and hold the new theme in the list: try **Delete…** while it is in use; choose **Standard**, then delete it.
  6. With **Daylight** in use, save a configuration (Settings → Save as new). Choose Standard, then load that configuration; then load **Stars**, then a day configuration.
  7. On the remote: open **⋯ → Appearance…** and choose **High contrast**.
  8. Quit and reopen the app.
  - Expect: 1: the change is immediate on both phones: buttons, menu items, top-bar buttons and segments in the theme's Action colour (no iOS blue anywhere, also in menus); High contrast: white actions, bold, larger text; Daylight: light screens and sheets with dark text, dark-blue actions; the live picture is never tinted. Check every screen at 320 pt for text that is hard to read (texts drawn in fixed white stay white on Daylight — note them). 2: Night: everything red, as night mode was; ⋯ hold leaves Night for the theme before ("Night off – Standard"), and back. 3: Save refused with the pair named ("Action on panel 2.0:1 — needs 4.5") and the ratios list shows it in red. 4: saved and in use at once. 5: the theme in use cannot be deleted (the item is greyed); after choosing Standard it is deleted after a confirmation. 6: "Configuration … loaded – theme Daylight"; Stars switches to Night ("night mode on"); a day configuration goes back. 7: both phones change. 8: the theme is kept. The log has "theme.chosen", "theme.refused", "theme.saved", "theme.deleted", "theme.applied" lines.

---

## G. Shooting: modes, timer and shutter

- [ ] **G1. Single photo** (camera phone, remote)
  1. Tap **Shoot**.
  2. Tap **Single**.
  3. Tap the shutter.
  - Expect: one photo in Photos. The note under More says picture adjustments are applied to every saved photo. (also automated: regression.sh)

- [ ] **G2. Quick presses** (camera phone, remote)
  1. In **Single**, tap the shutter as fast as you can, 10 times.
  2. Repeat in **Burst**.
  - Expect: every accepted tap gives a photo, in order; the small yellow number on the shutter counts photos still saving. (also automated: shutter.sh)

- [ ] **G3. Volume button as shutter** (camera phone)
  1. Press a volume button on the camera phone.
  - Expect: a photo is taken exactly as with the on-screen shutter (with the timer chosen).

- [ ] **G3b. Volume-up hold to lock** (camera phone, iPhone and Android; Design/Volume-Hold-Lock.md)
  1. Press volume up briefly. Expect: a photo.
  2. Press the Bluetooth clicker once (if you have one). Expect: a photo.
  3. Hold volume up for about a second. Expect: no photo; the yellow **AE/AF LOCK** label appears after half a second.
  4. Hold volume up again. Expect: no photo; the label goes and "Focus and exposure unlocked" shows.
  5. Press volume down briefly. Expect: a photo, as before.
  6. In Shoot → More…, set **Side buttons** to **Photo**, then hold volume up. Expect: one photo, no lock. Set it back to **Photo + hold lock**.
  7. Send diagnostics. Expect: each press logged with its length in ms ([VOLUME_HOLD]).

- [ ] **G4. Timer** (camera phone, remote)
  1. Next to the shutter, tap **2s**.
  2. Tap the shutter.
  3. Tap **5s**, shutter.
  4. Tap **Off**, shutter.
  - Expect: a large countdown over the picture and on the shutter, then the photo. Each device keeps its own timer (camera phone starts at 2s, remote at Off). (also automated: controls.sh)

- [ ] **G5. Steady timer and shake dot** (camera phone, remote)
  1. Tap the hand symbol (**Steady**) next to the shutter.
  2. Tap the scope lightly.
  3. Tap the shutter.
  - Expect: the dot below the photo reads **Shaking**, **Settling**, then **Still**. With Steady, "Waiting until steady…" and a hand on the shutter; the photo is taken once still. (also automated: steadiness.sh)

- [ ] **G6. RAW (DNG) too** (camera phone, remote)
  1. In **Single**, tap **More…**.
  2. Switch **RAW (DNG) too** on.
  3. Tap **Done**.
  4. At 1×, take a photo.
  5. At 2×, take a photo.
  - Expect: at 1× the photo in Photos has a RAW attached. At 2× the note says RAW is only taken at 1×, and the photo is saved without RAW; the app does not close. (also automated: regression.sh)

- [ ] **G7. RAW unavailable in other modes** (camera phone, remote)
  1. Choose **Burst**.
  2. Tap **More…**.
  3. Tap **RAW (DNG) too**.
  - Expect: an explanation "RAW is unavailable in Burst mode. Choose Single in Shoot…" with **OK**.

- [ ] **G8. Fast shutter** (camera phone, remote)
  1. In **Single**, tap **More…**.
  2. Switch **Fast shutter** on.
  3. Take several photos quickly.
  - Expect: the note explains less processing and slightly more grain; photos follow each other sooner. (also automated: fastshoot.sh)

- [ ] **G9. Pre-capture** (camera phone, remote)
  1. In **Single**, tap **More…**.
  2. Set **Pre-capture** to **1.0 s**.
  3. Tap **Done**.
  4. Tap the shutter just after something happens.
  - Expect: photos from up to the chosen time before the press are saved too. Choices: Off, 0.5, 1.0, 1.5, 2.0 s. (also automated: fastframes.sh)

- [ ] **G10. Burst size and keep** (camera phone, remote)
  1. Choose **Burst**.
  2. Tap **More…**.
  3. Set the shots with **−/+** (5 to 30).
  4. Choose **Keep 2** (or **Keep all**).
  5. Tap **Done**, then the shutter.
  - Expect: the note reads e.g. "Burst takes 10 full-resolution photos and keeps the 2 sharpest". That many photos are saved. (also automated: fastshoot.sh)

- [ ] **G11. High-speed burst** (camera phone, remote)
  1. In **Burst** → **More…**, switch **High-speed burst** on.
  2. Take a burst.
  - Expect: the note says lower-resolution live frames; the burst is faster. (also automated: fastframes.sh)

- [ ] **G12. Stack (short)** (camera phone, remote)
  1. Choose **Stack**.
  2. Keep the scope still on a still subject.
  3. Tap the shutter.
  - Expect: progress text while 12 photos are taken; one combined photo with less grain is saved. (also automated: regression.sh)

- [ ] **G13. Long stack** (camera phone, remote)
  1. In **Stack**, tap **More…**.
  2. Next to **Frames**, choose **100** (choices 12, 50, 100, 200, 300).
  3. Tap **Done**, then the shutter.
  4. After about 20 seconds, tap the shutter again (it shows a red square).
  - Expect: the note says frames are combined as they arrive, lined up on the stars or the scene; the second press stops it and keeps what was combined. (also automated: longstack.sh)

- [ ] **G14. Dark frames** (camera phone, remote)
  1. Cap the scope.
  2. In **Stack** → **More…**, open the **Dark** menu (**None ▾**).
  3. Tap **Take dark frames (cap the scope first)**.
  4. Uncap and run a long stack.
  5. Open the **Dark** menu again and tap **Remove dark frames**.
  - Expect: the menu reads **Kept ▾** after taking them, and the stack note mentions them. In a lit room it refuses ("too bright"). (also automated: dark.sh)

- [ ] **G15. Lucky: Whole picture and Small bright object** (camera phone, remote)
  1. Choose **Lucky**.
  2. Tap **More…**, choose **Target: Whole picture**, tap **Done**.
  3. Set a shutter of 1/100 s or faster.
  4. Tap the shutter.
  5. Repeat with **Small bright object**.
  - Expect: under the target, "Moon, landscape, large subjects" (Whole picture) or "Planet, distant light" (Small bright object). Whole picture takes 200 frames from the live picture and combines the sharpest; Small bright object takes 400. One combined photo each. The message says "Saved Lucky: best 20 of 200" and the photo's caption "Lucky best 20 of 200": never Moon or Planet (E30). In Czech: Celý obraz / Malý jasný objekt. (also automated: lucky.sh)

- [ ] **G16. Video and stabilizing** (camera phone, remote)
  1. Choose **Video**.
  2. Tap **More…**, switch **Stabilize video** on, tap **Done**.
  3. Tap the red shutter, record 10 seconds, tap again.
  4. Repeat with Stabilize off.
  - Expect: "● REC m:ss" while recording; a video without sound is saved; stabilized video is slightly cropped. The mode and stabilize controls are locked while recording. (also automated: regression.sh)

- [ ] **G17. "Start anyway?" questions** (camera phone, remote)
  - Observe when the phone is very hot, the battery very low or storage almost full, before a video, stack or Repeat.
  - Expect: "Phone too hot – start anyway?" (or battery / storage), with **Start anyway** and **Cancel**, and the note that the phone may stop recording or fail to save. Also when started with a volume button. (also automated: overlays.sh)

- [ ] **G18. Shutter refused while the camera is paused** (camera phone, remote)
  1. On the camera phone, swipe up to the home screen for a few seconds.
  2. Come back, and immediately press the shutter on the remote.
  - Expect: a "Camera paused: app in the background" warning while it is away; nothing hangs, and the shutter works again once the picture is back.

---

## H. Repeat (interval shooting) and the motion trigger

- [ ] **H1. Repeat settings** (camera phone, remote)
  1. On **Shoot**, tap **Repeat**.
  2. Switch **Repeat** on.
  3. Under **Every**, choose **5 s** (or **Custom** and use −/+).
  4. Switch **After a number of photos** on and set 5 photos.
  5. Tap **Done**.
  - Expect: the Repeat row reads "Every 5 s · 5 photos". At least one stop condition is always on. Repeat is not offered in Video mode ("Not in Video mode").

- [ ] **H2. Run and stop a Repeat** (camera phone, remote)
  1. Tap the shutter.
  2. Watch for two photos.
  3. Tap the shutter (red square) to stop.
  - Expect: a Repeat progress label below the photo; each photo saved as it is taken; the mode cannot be changed while it runs. Works with Single, Burst and Stack. (also automated: regression.sh)

- [ ] **H3. Stop after a time and at battery** (camera phone)
  1. In **Repeat**, switch **After a length of time** on, set 1 min.
  2. Under **Stop at battery**, choose a level just below the current charge (Off, 10, 20, 30, 50 %).
  3. Start a run.
  - Expect: the run stops at whichever comes first. The screen stays on during the run. (also automated: regression.sh)

- [ ] **H4. Timelapse** (camera phone, remote)
  1. In **Repeat**, switch **Make a timelapse video** on.
  2. Choose **15** photos per second.
  3. Run a short Repeat to the end.
  - Expect: when the series ends, a video made from its photos is saved next to them. (also automated: trails.sh)

- [ ] **H5. Star trails** (camera phone, remote)
  1. In **Repeat**, switch **Star trails (lighten)** on.
  2. Run a short Repeat to the end.
  - Expect: an extra photo keeping each spot's brightest moment. With a timelapse, the video shows the trails growing. The Repeat row ends "· trails". (also automated: trails.sh)

- [ ] **H6. Motion trigger** (camera phone, remote)
  1. On **Shoot**, next to "Trigger", choose **Med**.
  2. Tap **Armed**.
  3. Move a hand through the view.
  4. Tap **Armed** again to disarm.
  - Expect: a yellow **ARMED** chip below the photo; a photo is taken when something moves. If the phone itself moves, or the whole picture moves, the chip turns orange **PAUSED**. Armed is greyed out while Trigger is **Off**. (also automated: controls.sh)

---

## I. The remote: live view and controls

- [ ] **I1. Every control follows on both sides** (camera phone, remote)
  1. Change a slider on the remote.
  2. Change a different one on the camera phone.
  - Expect: within about a second each change shows on the other device. (also automated: controls.sh, ui-tests.sh)

- [ ] **I2. Tap to focus on the remote picture** (remote)
  1. With the loupe off, tap a spot on the remote's picture.
  - Expect: the camera focuses (and exposes, per the Tap setting) at that spot.

- [ ] **I3. Full screen on the remote** (remote)
  1. Tap the two-arrow button.
  2. Take a photo with the bottom-right shutter.
  3. Leave full screen.
  - Expect: as B8. Full screen is greyed out until connected.

- [ ] **I4. Last photo quick check** (remote)
  1. Set **Save photos on** to **Camera phone**.
  2. Take a photo.
  3. Tap the small picture to the right of the shutter.
  4. Switch between **Whole photo** and **Centre 100%**.
  5. Tap **Done**.
  - Expect: "Last photo" with the time taken and "saved on the camera phone". The centre view shows true sharpness.

- [ ] **I5. Remote's own battery warning** (remote iPhone or iPad)
  - Observe when the remote's own battery is low.
  - Expect: a warning "This phone's battery …" with tips (lower the brightness, lock this phone while you wait, set the picture to Original, use a power bank).

- [ ] **I6. Remote picture keeps up** (remote)
  1. Pan the scope while watching the remote.
  - Expect: the remote's picture follows smoothly with little delay; with a long shutter it slows (see D6).

---

## J. Settings (saved framings and configurations) and what photos record

- [ ] **J1. Open Settings** (camera phone, remote)
  1. Tap the **Settings** button in the top bar (called Setups before 2026-12-19) (stack icon; shows the framing name when one is chosen).
  - Expect: **In use** (framing, its fields, configuration), **Framings**, **Configurations**, **Framing fields**, **Photos**, **Location**.

- [ ] **J2. Ready-made configurations** (camera phone)
  1. Look in **Configurations**.
  - Expect: "Action", "Moon", "Planets", "Stars" and "Night scene" are there on a new install (unless deleted earlier; they are offered only once). Loading "Moon" sets Lucky, Moon, 1/250 s, ISO 200. Loading "Stars" sets a 100-frame stack at 1 s and night mode. (also automated: nightsetups.sh, fastshoot.sh)

- [ ] **J3. Save a configuration and load it back** (camera phone, remote)
  1. Tap **Save current settings as new…**.
  2. Type a name, tap **Save**.
  3. Close Settings and change zoom, EV and mode.
  4. Open Settings and tap the configuration.
  - Expect: every setting returns. After changing something, the configuration shows "changed" in orange with what changed, and the Settings button shows an orange dot. (also automated: controls.sh)

- [ ] **J4. Configuration menu** (camera phone, remote)
  1. Tap the ⋯ button on a configuration row.
  2. Try **Save current settings here…** (confirm **Save over it**).
  3. Try **Rename…**.
  4. Try **Delete…** (confirm **Delete**).
  - Expect: each does what it says; framings that used a renamed configuration follow the new name; after a delete they show it as not found.

- [ ] **J5. Framings** (camera phone, remote)
  1. Tap **New framing…**.
  2. Type a name and fill in a few detail fields.
  3. Choose a **Configuration**.
  4. Tap **Save**.
  5. Tap the new framing in the list.
  - Expect: the framing gets a tick; its configuration loads on the camera phone; the Settings button shows its name. An empty or duplicate name is refused with a message. The pencil edits it, the bin deletes it (confirm).

- [ ] **J6. Field names** (camera phone, remote)
  1. Tap **Field names: …**.
  2. Rename one field.
  3. Tap **Save**.
  4. Then open it again and tap **Back to defaults**, **Save**.
  - Expect: framings keep their values under the new name; an empty name goes back to the default.

- [ ] **J7. "Save photos on" reminder after loading** (camera phone, remote)
  1. Load a framing or configuration.
  - Expect: a blue note above the panel "Photos are saved on: … – right for "<name>"?" with **Change** (opens Save photos on) and **OK**.

- [ ] **J8. Record setup in photos** (camera phone, remote)
  1. In Settings, make sure **Record setup in photos** is on.
  2. Take a photo.
  3. Open it in Review and tap **Info**.
  - Expect: a caption (framing, configuration, mode, what took it) and the setup record. With the switch off, Info says "This photo carries no setup record."

- [ ] **J9. Record location and direction** (camera phone)
  1. In Settings, switch **Record location and direction** on.
  2. Answer the location question with **Allow While Using App**.
  3. Take a photo outdoors.
  4. Open it in Review and tap **Info**.
  - Expect: a status line under the switch; Info shows the position and a map. The photo also carries the compass direction and the angle above the horizon. Off by default. Outside temperature is not recorded. (also automated: capture-location-simulators.sh, on simulators only)

- [ ] **J9b. Calibrate the scope's aim** (camera phone on the scope; remote)
  1. With the phone mounted on the scope and **Record location and direction** on, open Settings. Under the switch it says "Scope aim not calibrated: the phone camera's direction is recorded…".
  2. Tap **Calibrate aim…**, choose **On a landmark**, enter the bearing of a distant landmark from a map (from true north) and its angle above the horizon (0 if it is about at your height).
  3. Aim the scope at the landmark, hold it still, tap **Calibrate**.
  - Expect: the message "Scope aim calibrated"; the line under the switch turns green and names the time, the landmark's bearing and the angle between the phone camera and the scope (about the eyepiece's angle on an angled eyepiece, e.g. 45°).
  4. Turn the scope to another known landmark and take a photo.
  - Expect: the photo records the scope's direction and angle (close to that landmark's), not the phone camera's (on an angled eyepiece the camera looks down; the old build wrote e.g. "aim 42.5° down"). The log line says "scope aim (calibrated, landmark) …".
  5. Try again while moving the scope.
  - Expect: "Not calibrated: the scope moved…", and the previous calibration stays.
  6. Repeat with **Level**: aim the scope level, tap **Calibrate**.
  - Expect: "(level, tilt only)"; photos record the scope's angle, the direction is the phone camera's.
  7. Take the phone off the adapter and put it back (a quick movement).
  - Expect: the line goes back to "not calibrated" (dropped because the phone was handled). **Clear aim calibration** does the same by hand.
  8. From the remote: the same line, **Calibrate aim…** and **Clear** work on the camera phone.

- [ ] **J10. Settings from the remote with an older camera phone** (remote)
  - Only with an older build on the camera phone.
  - Expect: "The camera phone runs an older version of justScope without saved settings…".

- [ ] **J11. Quick choice of five: pinned, then recent** (camera phone, remote)
  1. Have at least six configurations saved. Load three of them from Settings, one after the other.
  2. Close Settings and tap the **Settings** button once.
  - Expect: a short list opens: the three just loaded, the last one first (clock icon, a tick on the one in use), then others up to five, then **All settings…**. Choosing one loads it at once and the list closes; nothing stays over the picture.
  3. Open **All settings…**, tap the pin beside two configurations, close, tap the **Settings** button.
  - Expect: the two pinned come first (pin icon), in the order pinned; the most recently loaded fill the other three.
  4. Pin five; try a sixth.
  - Expect: "Up to 5 can be pinned. Unpin one first." The list shows only the five pinned.
  5. Rename a pinned configuration, then delete one.
  - Expect: the renamed one stays pinned under its new name; the deleted one leaves the list.
  6. On the remote: the same list, and a choice loads on the camera phone. (Automated: setups.sh; the order rule: QuickSettingsCheck.)

---

## K. Save photos on and transfer to the remote

- [ ] **K1. Camera phone only** (camera phone, remote)
  1. Open the ⋯ menu → **Save photos on: …**.
  2. Choose **Camera phone**.
  3. Tap **Done**, then take a photo.
  - Expect: the explanation says photos stay on the camera phone and can be reviewed only there. The photo is in the camera phone's Photos only. (also automated: transfer.sh)

- [ ] **K2. Remote only** (camera phone, remote)
  1. Choose **Remote**.
  2. Take a photo.
  3. Check Photos on both devices.
  - Expect: the photo is on the remote, and not on the camera phone (it is deleted there only after the remote has checked it arrived intact). (also automated: transfer.sh)

- [ ] **K3. Both** (camera phone, remote)
  1. Choose **Both**.
  2. Take a photo.
  - Expect: the photo is in Photos on both devices. (also automated: transfer.sh)

- [ ] **K4. First-time Photos question on the remote** (remote)
  1. On a remote that has never saved photos, choose **Remote** or **Both**.
  - Expect: a card "Save photos on this iPad/iPhone" with **Continue** and **Not now**. Continue shows iOS's own question; Not now keeps photos waiting on the camera phone.

- [ ] **K5. Photos access off on the remote** (remote)
  1. In iOS Settings → justScope → Photos, choose **None**.
  2. Go back to justScope and take a photo with **Remote** chosen.
  - Expect: a line in **Now** and below the photo saying photos will wait on the camera phone, with **Open Settings** (or **Allow…** if never asked). After allowing, the waiting photos arrive.

- [ ] **K6. Photos wait while disconnected** (camera phone, remote)
  1. Choose **Remote**.
  2. Close justScope on the remote.
  3. Take 3 photos on the camera phone.
  4. Open justScope on the remote.
  - Expect: the line below the camera phone's photo says photos are waiting to send; after reconnecting they arrive, and "Nothing waiting to send" returns.

- [ ] **K7. Also send RAW and videos** (camera phone or remote)
  1. With **Remote** or **Both**, switch **Send RAW too** on.
  2. Switch **Send videos too** on.
  3. Take a RAW photo and a short video.
  - Expect: both arrive on the remote. With the switches off, RAW files and videos stay on the camera phone.

- [ ] **K8. Sending progress** (camera phone, remote)
  1. Take a burst with **Remote** chosen.
  2. Open **Save photos on**.
  - Expect: **Now** shows "Sending photo 1 of N" and what is waiting. Tapping the transfer line below the photo opens this sheet too.

- [ ] **K9. Connection lost while the sheet is open** (remote)
  1. On the remote, open **Save photos on** while connected.
  2. Close justScope on the camera phone.
  - Expect: the choices, the session name and the albums switch turn grey, and "Not connected to the camera phone" appears under **Now**. While not connected, the ⋯ menu does not offer **Save photos on**.

- [ ] **K10. Low storage on the camera phone** (camera phone)
  - Observe only when storage is low with photos waiting.
  - Expect: "Storage low (… free), N waiting to send. Connect the remote, or choose Camera phone."

---

## L. Photo names, session name and albums

- [ ] **L1. Name without a session** (camera phone)
  1. Open **Save photos on: …**.
  2. Clear **Session name**.
  3. Tap **Done**.
  4. Take a Single photo.
  5. In Photos, swipe up on the photo (or tap the info button).
  - Expect: the name looks like `justScope_2026-12-17_2245_Single_001`: date, time, shooting mode, number (with **Record setup in photos** on, the default). (also automated: photonames.sh)

- [ ] **L2. Name with a session** (camera phone)
  1. Type `Jupiter 17 Dec` as the session name.
  2. Tap **Done**.
  3. Take a photo in **Lucky**.
  - Expect: the name looks like `justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_002`. The example under the field shows the pattern while you type. (also automated: photonames.sh)

- [ ] **L3. Numbers count up and restart each day** (camera phone)
  1. Take three photos.
  - Expect: the numbers go 003, 004, 005. On the next day numbering starts at 001 again.

- [ ] **L4. Every mode gets the mode in its name** (camera phone)
  1. Take one photo each in **Burst**, **Stack**, **Lucky** and **Video**.
  - Expect: the mode appears before the number (…_Burst_…, …_Stack_…, …_Lucky_…, …_Video_…).

- [ ] **L4b. Mode in the name with "Record setup in photos" off** (camera phone)
  1. In **Settings**, switch **Record setup in photos** off.
  2. Take a Single photo and a Burst.
  3. Switch it back on.
  - Expect: the names still read …_Single_… and …_Burst_… (fixed 2026-12-17; also automated: photonames.sh).

- [ ] **L5. Same name on both devices** (camera phone, remote)
  1. Choose **Both**.
  2. Take a photo.
  - Expect: the photo has the same name in Photos on the camera phone and on the remote.
  - Known limit: with **Record setup in photos** off, and for videos, the remote names the item itself, so the time and number in its name can differ from the camera phone's. Session and album are the same.

- [ ] **L6. Search Photos by session** (camera phone, remote)
  1. In the Photos app, search for `Jupiter`.
  - Expect: the session's photos are found (the session name is in each photo's caption).

- [ ] **L7. Albums** (camera phone, remote)
  1. Make sure **Put photos in albums** is on.
  2. Take a photo with a session name set.
  3. Take a photo with no session name.
  4. Open Albums in the Photos app.
  - Expect: the first is in "justScope – Jupiter 17 Dec", the second in "justScope". The sheet's footer names the album. The first time, iOS asks for library access; **Limited** is enough. (also automated: photonames.sh)

- [ ] **L8. Albums off** (camera phone)
  1. Switch **Put photos in albums** off.
  2. Take a photo.
  - Expect: the photo is saved but put in no album; the footer says "Albums: off".

- [ ] **L9. Library access refused for albums** (camera phone)
  1. Answer the library question with **Don't Allow**.
  2. Take a photo.
  - Expect: the photo is still saved; it is just not put in an album.

- [ ] **L10. Session name from the remote** (remote)
  1. On the remote, type a session name in **Save photos on**.
  2. Tap **Done**.
  3. Take a photo.
  - Expect: the camera phone uses that session name too (the setting belongs to the camera phone).

---

## M. Review and editing (iPhone and iPad)

Review opens only on the device(s) that photos are saved on.

- [ ] **M1. Where the photo button appears** (camera phone, remote)
  1. Choose **Camera phone**, take a photo, look right of each shutter.
  2. Choose **Remote**, take a photo, look again.
  3. Choose **Both**, take a photo, look again.
  - Expect: Camera phone: the camera phone has a photo button that opens Review; the remote has only the last-photo quick check (I4). Remote: the camera phone has no photo button; the remote's opens Review. Both: Review opens on both.

- [ ] **M2. Review grid and sources** (camera phone or remote)
  1. Tap the photo button.
  2. Tap **Recent**, **justScope**, **All** in turn (short names since 2026-12-25; on a 320-point-wide phone and in Czech too).
  - Expect: Recent shows photos from the last 24 hours, newest first; justScope the app's albums; All the whole library. Empty sources say so ("No photos taken in the last 24 hours.", "Photos has no justScope albums yet."). **Done** at the top left closes Review. Nothing at the top overlaps or is cut, also in select mode (**Select all**/**Select none** and **Done**) and with the remote's sharpness-check button; the log has "review: review top bar check PASS …" (never "layout self-check FAILED: review top bar").

- [ ] **M2b. "justScope album" with a session name** (camera phone or remote)
  1. Set a session name and take a photo (it goes to "justScope – <session>").
  2. Open Review and tap **justScope album**.
  - Expect: the new photo is listed. This source shows the photos of every justScope album: "justScope", each session album and "justScope Tests" (fixed 2026-12-17; also automated: photonames.sh).

- [ ] **M3. Photo arriving** (remote)
  1. With **Remote** or **Both**, open Review on the remote.
  2. Take a burst on the camera phone.
  - Expect: grey "Arriving" squares, replaced by the photos as they arrive.

- [ ] **M4. Sharpness check inside Review** (remote)
  1. With a photo just taken, open Review on the remote.
  2. Tap the scope symbol at the top left.
  - Expect: the "Last photo" quick check opens (as in I4).

- [ ] **M5. One photo: browse, 100 %, flag, reject** (camera phone or remote)
  1. Tap a photo in the grid.
  2. Tap **100%**, then **Fit**.
  3. Tap **Next** and **Previous**.
  4. Tap **Flag**, then **Unflag**.
  5. Tap **Reject**, then **Keep**.
  - Expect: the title shows "3 of 12"-style position; 100% shows full detail; Flag marks it as a favourite in Photos.

- [ ] **M6. Info** (camera phone or remote)
  1. Tap **Info** on a photo.
  - Expect: **Photo** (taken, size, edited yes/no), **Setup record** and **Location** (with a map when present). **Done** closes it.

- [ ] **M7. Delete one photo** (camera phone or remote)
  1. Tap **Delete** on a test photo.
  2. Confirm in iOS's question.
  - Expect: the photo is gone from Photos and Review shows the next one.

- [ ] **M8. Delete rejected** (camera phone or remote)
  1. Reject two test photos.
  2. In the grid, open the ⋯ button at the top right.
  3. Tap **Delete rejected (2)**.
  4. Confirm.
  - Expect: exactly those two are deleted. **Reload** in the same menu refreshes the grid.

- [ ] **M9. Compare** (camera phone or remote)
  1. In the grid, press and hold a photo until it is ticked.
  2. Tap one, two or three more photos.
  3. Tap **Compare** in the bar at the bottom.
  4. Tap **100%**.
  - Expect: Compare is greyed out with one photo or with five or more. Two photos side by side (stacked when upright); three or four in a 2 × 2 grid. There is no Compare button at the top any more.

- [ ] **M9b. Choose several photos** (camera phone, remote, Mac; at 320 pt and in Czech)
  1. Open Review the first time after this build.
  2. Press and hold a photo for half a second.
  3. Tap three more photos, then tap one of them again.
  4. Tap **Select all**, then **Select none**, then tick two again.
  5. Tap **Flag**, then **Reject**, then **Share** (cancel the share sheet).
  6. Tap **Done**.
  - Expect: a tip "Tip: hold a photo to choose several." shows once (✕ closes it; it never shows again). The hold ticks the photo with a light tick you can feel; ticked photos are dimmed with a tick top-right; the bar says "N selected". Select all becomes Select none when all shown are ticked. Flag and Reject mark all ticked photos (tapping again unmarks). Share offers the photos as files. Done leaves select mode and clears the ticks. Also reachable without a hold: ⋯ → **Choose photos…**. With VoiceOver, a photo has the action "Choose several".

- [ ] **M9c. Delete several** (camera phone or remote; use test photos only)
  1. On **All**, tick two justScope photos and one photo from the Camera app.
  2. Tap **Delete**.
  3. Read the message, tap **Delete 2 photos**.
  4. Confirm in the system's dialog.
  - Expect: the app's question names the count of justScope photos ("Delete 2 photos taken with justScope?"), says they move to Recently Deleted for 30 days and that 1 photo not taken with justScope is not deleted. After the system's dialog the message says "Moved to Recently Deleted: 2" and both are in Photos → Recently Deleted. Cancelling either dialog says "Nothing deleted." With only non-justScope photos ticked, Delete is greyed out.

- [ ] **M9d. Search and filter** (camera phone, remote, iPad, Mac; at 320 pt and in Czech)
  1. Tap ⋯ → **Search and filter…**.
  2. Type a session name without accents (e.g. "zabradli" for "Zábradlí").
  3. Clear it; choose **Kind** Stack and **Marked** Flagged.
  4. Open **Setup**, **Exposure**, **Location**, **Direction**, **Other**; try each.
  5. Choose **Sort** Oldest first, close the panel.
  6. Quit justScope, open Review again.
  7. Tap ✕ on the "Filtered" line.
  - Expect: the panel slides in from the right (about 85 % wide on a phone; a column beside the grid on iPad and Mac). "Indexing X of Y…" shows while it reads photos the first time, and the grid never waits. Only values present are offered, with counts; the exposure sliders snap to the values present; Direction says whether it uses the scope's aim or the phone camera's. Accents and capitals do not matter in the search. "Filtered: X of Y ✕" shows above the grid while any filter is set; tapping it reopens the panel. The filter and sort are still there after quitting. ✕ clears every filter (the sort stays). ⋯ → **Rebuild photo index** reads every photo again. Photos from other apps are listed and match only date, Marked and Location.

- [ ] **M9e. Hold a photo for its setup** (camera phone or remote)
  1. Open a justScope photo (fitted, not 100 %).
  2. Press and hold the photo; keep holding.
  3. Let go.
  - Expect: the first time, a tip "Tip: hold the photo to see how it was taken." After half a second a dark card shows the framing, configuration, mode, shutter, ISO, EV, zoom, focus, white balance, direction and elevation (with "scope" or "phone camera"), location yes/no and the date; it disappears on release or when the finger moves. At 100 % the finger scrolls instead. **Info** shows the same at any time; VoiceOver offers "Setup details".

- [ ] **M10. Edit a photo** (camera phone or remote)
  1. Open a photo and tap **Edit**.
  2. Move **Exposure**, **Temperature**, **Tint**, **Haze**.
  3. Move **Vignette** and **Colour fringe**.
  4. Move **Sharpening** and **Noise reduction**.
  5. Move **Straighten** and the four crop sliders.
  6. Tap **Save**.
  - Expect: the preview follows each change; after Save the photo in Photos shows the edit, and Info says Edited: Yes. **Reset all** clears the sliders before saving.

- [ ] **M11. Revert to Original** (camera phone or remote)
  1. On an edited photo, tap **Edit**.
  2. Tap **Revert to Original**.
  3. Confirm.
  - Expect: the warning that every edit is removed, also those made in Photos; the original returns.

- [ ] **M12. Photo edited elsewhere** (camera phone or remote)
  1. Edit a photo in the Photos app.
  2. Open it in Review and tap **Edit**.
  - Expect: a note that the photo has edits made elsewhere and new settings apply on top.

- [ ] **M13. No Photos access** (camera phone or remote)
  1. In iOS Settings → justScope → Photos, choose **None** (or add only).
  2. Open Review.
  - Expect: "No access to Photos" with **Open Settings**.

- [ ] **M14. Keyboard on iPad** (remote iPad with a keyboard)
  1. Open a photo in Review.
  2. Press the left and right arrows, **F**, **X**, **I**, **Z**, ⌘E.
  - Expect: previous/next, flag, reject, info, 100 %, edit.

- [ ] **M15. A just-taken photo is missing** (camera phone, remote)
  - Observe only.
  - Expect: if a photo has not reached Photos within about 10 seconds, the line below the picture says "Last photo not in Photos" (or names the other device).

---

## N. Mac

- [ ] **N1. Mac opens in Review** (Mac)
  1. Open justScope on the Mac.
  - Expect: the Review screen (no camera, no remote). The menu bar says justScope.

- [ ] **N2. Mac review and editing** (Mac)
  1. Repeat M2, M5, M6, M9, M10 and M11 on the Mac.
  - Expect: the same results.

- [ ] **N3. Photo menu and shortcuts** (Mac)
  1. Open a photo.
  2. Open the **Photo** menu in the menu bar.
  3. Try each item, then the same with its shortcut.
  - Expect: Previous (←), Next (→), Flag / Unflag (F), Reject / Keep (X), Compare with Next (⇧⌘C), Edit… (⌘E), Revert to Original… (⇧⌘R), Assistants… (⌥⌘A). Info is I, Delete is ⌘⌫, 100 % is Z.

- [ ] **N4. About and Send diagnostics on the Mac** (Mac)
  1. Open the **justScope** menu → **About justScope**.
  2. Open the **Help** menu → **Send diagnostics**.
  - Expect: About shows version, build and date. Send diagnostics opens the note sheet and then Mail or a share sheet.

- [ ] **N5. Assistants screen** (Mac)
  1. In Review, open the ⋯ button → **Assistants…**.
  2. Switch **Let assistants on this Mac use justScope** on.
  3. Tap **Copy** under one assistant.
  4. Tap **Stop all assistants now**.
  5. Tap **Resume**.
  - Expect: a status line ("Listening…", or "Not listening…" with the reason), setup steps for Claude Desktop, ChatGPT for Mac, Antigravity, Gemini CLI and Claude Code with **Copy**, and the note that deleting, sharing and sending are never available to assistants. Stop refuses every request until Resume. (also automated: connector.sh)

- [ ] **N6. Approval card** (Mac)
  - Only with an assistant connected: ask it to change a photo.
  - Expect: a card "Allow <assistant> to change this photo?" with the photo's date and size, a countdown ("No answer in N s counts as Don't allow"), **Allow**, **Don't allow** and **Stop all assistants**. A revert always asks.

---

## O. Warnings: battery, heat and storage

- [ ] **O1. Warnings shrink to icons** (camera phone, remote)
  - Observe any warning (battery, heat, storage, failed save).
  - Expect: it shows its full text for a few seconds, then shrinks to a small coloured icon. Tapping the icon shows the text again; battery warnings open tips; some have an ✕ to dismiss. Nothing stays over the photo. (also automated: overlays.sh)

- [ ] **O2. Camera phone battery** (camera phone, remote)
  - Observe when the camera phone's battery is low (amber) and very low (red).
  - Expect: "Camera phone battery …" on both devices, with tips (Low Power Mode, Original view, lock the remote while waiting, keep out of the sun, power bank).

- [ ] **O3. Hot phone** (camera phone)
  - Observe during a long sunny session.
  - Expect: "Phone hot – Enhanced view off to cool it; photos still enhanced", then if hotter "Phone too hot – camera may stop…". If the camera pauses: "Camera paused: phone too hot".

- [ ] **O4. Storage** (camera phone)
  - Observe when storage is low.
  - Expect: "Storage low (… free)", then red "Storage almost full (… free)".

- [ ] **O5. Video skipped frames** (camera phone)
  - Observe during long videos on a hot or busy phone.
  - Expect: "Video skipped N frames – phone busy", dismissible.

- [ ] **O6. Long session** (camera phone, remote)
  1. Run the two devices connected for 30 minutes or more, with photos every few minutes.
  - Expect: the connection holds or recovers by itself; warnings are sensible; neither app closes.

---

## P. Siri and Shortcuts

Siri was checked automatically for what each action does, but never by voice. Speak each phrase with the phone unlocked.

- [ ] **P1. Take a photo by voice** (camera phone)
  1. Say "Take a photo with justScope".
  - Expect: justScope opens and takes a photo. If the phone is too hot or low, Siri asks first. (also automated: assistant.sh)

- [ ] **P2. Take a photo by voice through the remote** (remote iPhone or iPad)
  1. With the remote connected, say "Take a photo with justScope" to the remote.
  - Expect: the camera phone takes the photo. (also automated: assistant.sh)

- [ ] **P3. Video, Repeat and trigger by voice** (camera phone or remote)
  1. Say "Start video in justScope", then "Stop video in justScope".
  2. Say "Start Repeat in justScope", then "Stop Repeat in justScope".
  3. Say "Arm the justScope motion trigger", then "Disarm the justScope motion trigger".
  - Expect: each does what it says. (also automated: assistant.sh)

- [ ] **P4. Settings by voice** (camera phone or remote)
  1. Say "Set justScope to Burst".
  2. Say "justScope focus at infinity".
  3. Say "Set justScope exposure to plus 1".
  4. Say "Zoom justScope" and answer with a number.
  - Expect: each setting changes. (also automated: assistant.sh)

- [ ] **P5. Configurations, framings and status by voice** (camera phone or remote)
  1. Say "Load Moon in justScope".
  2. Say "justScope status".
  - Expect: the configuration loads; Siri reads the camera's status. Framing selection and Lucky target are in the Shortcuts app as actions. (also automated: assistant.sh)

- [ ] **P6. Shortcuts app** (camera phone)
  1. Open the Shortcuts app.
  2. Find justScope's actions.
  - Expect: Take Photo, Start or Stop Video, Start or Stop Repeat, Arm or Disarm Motion Trigger, Set Shooting Mode, Set Lucky Target, Set Zoom, Set Focus, Set Exposure, Set Exposure Compensation, Load Configuration, Select Framing, Camera Status. None deletes or sends anything.

---

## Q. Diagnostics and About

- [ ] **Q1. About** (camera phone, remote)
  1. Open the ⋯ menu → **About justScope**.
  - Expect: "justScope by SearchingFool Publishing", **Version**, **Build**, **Built** (date), and the advice to quote them when reporting. **Done** closes it.

- [ ] **Q2. View the log** (camera phone, remote)
  1. Open the ⋯ menu → **View the log**.
  - Expect: "Preparing the log…", then the text that Send diagnostics would send. Names and notes you typed appear as ‹text 1›, ‹text 2›, never in full. (also automated: logging.sh)

- [ ] **Q3. Send diagnostics with Mail** (camera phone, remote)
  1. Open the ⋯ menu → **Send diagnostics**.
  2. Type a note in "What happened, and roughly when?".
  3. Tap **Send**.
  - Expect: a Mail message to justscope@searchingfool.com with your note and a file attached; on the remote, the camera phone's log is included ("Getting the camera phone's log…"). No photos are sent. (also automated: logging.sh)

- [ ] **Q4. Send diagnostics without Mail** (a device without the Mail app set up)
  1. Tap **Send diagnostics**, then **Send**.
  - Expect: the sheet shows the support address with **Copy address**, then a share sheet (AirDrop, Files, other mail apps).

- [ ] **Q5. Cancel** (camera phone or remote)
  1. Tap **Send diagnostics**.
  2. Tap **Cancel**.
  - Expect: nothing is sent.

---

## R. Languages

The German, Portuguese (Portugal) and Czech texts are first drafts waiting for review by native speakers.

- [ ] **R1. Each language** (camera phone, remote iPhone, remote iPad)
  1. In iOS Settings → justScope → **Language**, choose **Deutsch**.
  2. Open justScope and visit every tab, the More cards, Repeat, Settings, Save photos on, Review and About.
  3. Repeat for **Português (Portugal)** and **Čeština**.
  - Expect: all on-screen text is in that language; nothing is cut off or overlaps at Display Zoom (320 points wide) or on the iPad; numbers use the language's decimal mark. Note any wrong or odd wording.

- [ ] **R2. Permission questions in each language** (camera phone)
  - With a fresh install in each language.
  - Expect: iOS's Camera, Local Network, Photos and Location questions carry justScope's explanation in that language.

- [ ] **R3. Siri in another language** (camera phone)
  - Only if wanted: set Siri to German and try P1.
  - Expect: record what happens; the spoken phrases are written in English.

- [ ] **R4. Mac in each language** (Mac)
  1. In macOS System Settings → General → Language & Region → Applications, set justScope to each language.
  - Expect: as R1 for the Mac screens and menus.

---

## Unclear — check with the developer

1. **Mac assistant connector in this build.** The Assistants screen can say "This build doesn't contain the helper yet. It comes with the signed Mac app". Is N5/N6 testable by hand on the current Mac build, or only in the automated run?
2. **Mac controlling the camera.** The automated connector test joins the phones' connection as a remote. Is camera control from a Mac assistant meant to be user-facing now, or test-only? The Development Plan lists "a decision on camera control from the Mac" as open.
3. **Reject marks across devices.** Flag uses the Photos favourite (shared), but Reject seems to be kept by justScope on that device only. Should a photo rejected on the remote also show as rejected on the camera phone or the Mac?
4. **Siri testing scope.** The plan puts new Siri work on hold until the spoken checklist is run. Is section P the run the owner wants, or only P1–P2 for now?
5. **Translations.** The three languages are drafts. Should R1 report wording, or only layout and missing text for now?
6. **Temperature in photos.** Not recorded (no weather source). Confirm it is out of scope, so its absence is not reported as a defect.
7. **Volume-button shutter on the remote.** The code wires the hardware buttons on the camera phone only. Is a volume-button shutter on the remote expected?

### Defects found while writing this playbook (both fixed 2026-12-17)

Found by reading the code; fixed the same day, with a device test each (photonames.sh). Items L4b and M2b check them by hand.

1. **The mode is missing from photo names when "Record setup in photos" is off.** The name gets its mode only from the setup record, so with that switch off, photos (other than videos) are named without …_Single_…, …_Burst_… and so on, though the sheet says the mode is in the name.
2. **Review's "justScope album" misses session albums.** With a session name, photos go to "justScope – <session>", and test photos go to "justScope Tests", but Review's album source opens only the album called exactly "justScope". With a session set, that source shows none of the new photos, or "Photos has no album called "justScope"".

---

## How to report a problem

1. Note the time, and what you did just before.
2. On the device where it went wrong, open the ⋯ menu (on the Mac: the **Help** menu).
3. Tap **Send diagnostics**.
4. In "What happened, and roughly when? (optional)", write the item number from this playbook (for example "K6"), what you expected and what you saw.
5. Tap **Send**.
6. Send the Mail message (or, without Mail, share the file to justscope@searchingfool.com).
7. If it happened on the remote, send from the remote: it also collects the camera phone's log. If both devices behaved oddly, send from each.
8. Quote the **Version** and **Build** from **About justScope** if you report it any other way.
