# justScope

**File:** README.md
**Description:** User guide and build instructions for justScope, an iPhone camera app for digiscoping (taking photos through a spotting scope or telescope).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
**Created:** 2026-12-09
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket): metering choice, exposure bracketing, zebra level and blinking blown areas; earlier Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote): Using a Mac as the remote (English and Czech); earlier Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): Record location and direction (Setups › Location), merged with worker-assist's Siri and Shortcuts, Mac connector (after worker-loupe: one panel height, More… card, loupe only on the picture; worker-fieldlink: choosing where photos are saved; connecting notes)

*justScope by SearchingFool Publishing (formerly DigiScope).*

justScope is a camera app built for one job: taking sharp photos with an iPhone mounted on the eyepiece of a spotting scope or telescope.

The built-in Camera app is hard to use for this. It switches lenses on its own, turns on macro mode, refocuses at the wrong moment, and makes you press the screen, which shakes the scope. justScope stays on one lens and gives you full manual control. A second iPhone can act as a remote with a live view, so you never have to touch the phone on the scope.

## Install with TestFlight

The easiest way to get justScope is the free public beta. You don't need a Mac.

1. On your iPhone, open this link: **[https://testflight.apple.com/join/DJaf3JzU](https://testflight.apple.com/join/DJaf3JzU)**
2. If asked, install Apple's free **TestFlight** app from the App Store, then open the link again.
3. Tap **Accept**, then **Install**.

justScope then appears on your home screen like any other app. TestFlight tells you when there's a new version. Each beta version works for 90 days, and a newer one is posted before then.

If you'd rather build it yourself, see [Building and installing](#building-and-installing).

## Contents

- [Install with TestFlight](#install-with-testflight)
- [What you need](#what-you-need)
- [Quick start](#quick-start)
- [The camera screen](#the-camera-screen)
- [The control panel](#the-control-panel)
  - [Picture adjustments](#picture-adjustments)
  - [Repeat](#repeat)
- [Taking a photo](#taking-a-photo)
- [Framings and configurations (Setups)](#framings-and-configurations-setups)
- [Using a second iPhone as a remote](#using-a-second-iphone-as-a-remote)
- [Using an iPad as the remote](#using-an-ipad-as-the-remote)
- [Using a Mac as the remote](#using-a-mac-as-the-remote)
- [Siri and Shortcuts](#siri-and-shortcuts)
- [Choosing where photos are saved](#choosing-where-photos-are-saved)
- [Digiscoping tips](#digiscoping-tips)
- [Troubleshooting](#troubleshooting)
- [Sending diagnostics](#sending-diagnostics)
- [Roadmap](#roadmap)
- [Building and installing](#building-and-installing)
- [How it works](#how-it-works)

## What you need

- An iPhone on iOS 18 or later. It's tested on an iPhone 12 (iOS 26) and an iPhone 13 (iOS 27).
- A phone adapter that holds the iPhone's main camera centred on the eyepiece. A phone held by hand cannot stay centred or still enough.
- A second iPhone, or an iPad, if you want the remote (optional). An iPad works as the remote only.
- The TestFlight app, to install justScope from the [public beta](#install-with-testflight). Or, to build it yourself, a Mac with Xcode and an Apple developer account. See [Building and installing](#building-and-installing).

If you would like a justScope release for a particular device, tell us the model and operating system version in [GitHub Issues](https://github.com/lballaty/iphoneScope/issues). We are willing to make a release for it when reasonably possible.

## Quick start

1. Mount the iPhone on the scope so the **main (1x) camera** lines up with the eyepiece.
2. Open justScope. Allow **Camera** access the first time.
3. Point the scope at your subject and centre it in the eyepiece.
4. Open the **Zoom** tab and zoom in until the dark ring around the picture is gone.
5. Tap your subject on the screen. justScope focuses there, sets the exposure, and locks both.
6. Press the round **shutter** button, or a **volume button**. With the default 2-second timer, the phone waits 2 seconds, then takes the photo once any shake has settled.
7. The photo is saved to your **Photos** app. Allow Photos access the first time.

**Your settings are remembered** when you close the app, restart the phone or update the app: zoom, focus (a locked position, including focus set by tapping), exposure (manual values, compensation, the exposure lock), white balance (a lock comes back exactly), RAW, mode, trigger sensitivity and **Armed** (an armed phone starts watching as soon as it opens), picture adjustments, Repeat settings, Stabilize, timer, grid, exposure warnings, night mode, Enhanced/Original, loupe, full screen and the open tab. A locked exposure is locked again once the camera has settled on the current light. A Repeat run or video that was running is not resumed. On the remote, full screen is kept but only shows while a camera is connected, so the remote is never without its top bar.

**Shared by both phones:** Enhanced/Original and night mode; changing them on either phone changes both. The timer, grid, exposure warnings and loupe are set on each phone separately.

## The camera screen

From top to bottom:

**Top bar**

| Item | What it means |
|---|---|
| **AF** | Turns yellow when focus is locked or set by hand. |
| **AE** / **M** | **AE** turns yellow when exposure is locked. It changes to **M** when exposure is set by hand. |
| **WB** | Turns yellow when the colour (white balance) is locked or set by hand. |
| Green antenna | A remote phone is connected. |
| **Setups** button (stacked rectangles) | Shows the name of the framing in use (or **Setups**), with an orange dot when a setting has changed since its configuration was loaded. Opens the [Setups](#framings-and-configurations-setups) sheet. On a narrow screen it sits on its own line under the top bar. |
| Full-screen button (two diagonal arrows) | Shows the picture on the **whole screen**, with only three buttons at the bottom: **leave full screen**, **loupe** and the **shutter**. Tap to focus, volume-button shutter and the timer all still work. |
| Magnifier button | Turns the **loupe** on or off: a 4× enlarged view, for judging focus. It only changes what you see, not the photo. See [The loupe](#the-loupe) below. |
| **⋯** menu | **Grid** on/off, **Exposure warnings** on/off, **Night mode (red)** on/off (both phones), **Save photos on** (see [Choosing where photos are saved](#choosing-where-photos-are-saved)), **Screen off (tap to show)**, and **Use this phone as remote**. |

**Phone warnings** (top left of the picture, on both phones)

When something about the camera phone could stop you shooting, a coloured line appears at the top of the picture. **Amber** means take care; **red** means it's likely to affect your photos or video.

On a **phone**, the line shows for about 6 seconds and then shrinks to a small amber or red **icon**, so it never hides what you're looking at. **Tap the icon** to read it again. A warning shows its text again by itself when it gets worse (amber to red). Tap the text to shrink it straight away. On the **iPad** the text stays, since there's room for it.

| Warning | When it appears | What to do |
|---|---|---|
| **Phone hot – Enhanced view off** (amber) / **Phone too hot – camera may stop** (red) | iOS reports the phone as hot / critically hot | While hot, both phones show the **Original** picture to cool the phone: the Enhanced view is what heats it most. **Photos and videos still get the adjustments.** The Enhanced view comes back by itself once the phone has cooled. Shade the phone, take it out of a case, pause; charging adds heat too. iOS may stop the camera when it's critically hot. |
| **Camera phone battery n%** (amber below 30%, red below 10%) / **This phone's battery n%** (the remote's own) | Not shown while charging | **Tap it for tips** to make the battery last, most effective first: set the view to Original, lock the remote while you wait, Low Power Mode, keep the phone out of the sun, a power bank. |
| **Storage low** (amber below 2 GB) / **Storage almost full** (red below 500 MB) | Checked every minute and before a video, stack or Repeat run | Free space on the phone. |
| **Photo / Video / Timelapse not saved – reason** (red) | Saving to Photos failed | Read the reason (often Photos access); tap **×** to close it. It stays until you do. |
| **Camera paused: reason** (red) | iOS took the camera away, e.g. the app went to the background, another app is using the camera, or the phone is too hot | Goes away by itself when the camera is back. A video or Repeat run stops and is saved. |
| **Video skipped n frames – phone busy** (amber) | A video left out more than 2 frames | Usually from heat or too much running at once. Tap **×** to close it. |

Starting a **video**, a **Stack** or a **Repeat** run while a red heat, battery or storage warning is showing asks **"… – start anyway?"** first, on whichever phone you pressed. Single photos and bursts are never held up. The motion trigger doesn't ask: it fires as set.

**Exposure warnings** (⋯ menu)
- A small **brightness graph** (histogram) at the top right: dark tones on the left, bright on the right.
- Areas that are **blown out** (pure white, no detail left) are marked **red** on the picture, and the graph says how much, e.g. "Blown 2.4%". Lower EV or the shutter speed until the red disappears from your subject. Watch for this on white birds, sunlit water, snow and the Moon.
- **Zebra level** (⋯ → Screen and power → Picture aids): mark earlier, from 90 %, 95 % or 98 % of full brightness (98 % is the plain blown marking), or only pure white (100 %). Parts between the level and blown get **red stripes**; blown parts stay solid red.
- In Review, the **triangle** button at the top of a photo makes its blown parts **blink**.
- For white birds and the Moon, try **Protect highlights** (the metering button in the Expo tab) and **Bracket** (Shoot → More…).

**Night mode** (⋯ menu)
- Turns the whole screen a dim red, so your eyes stay adjusted to the dark. Each phone has its own setting.
- For the whole phone, not just this app, iOS can do the same: Settings → Accessibility → Display & Text Size → Colour Filters → Colour Tint (red).

**Picture**

- Shows exactly what the photo will contain.
- **Tap** anywhere to focus and set the exposure at that spot. A yellow square marks the spot, and focus and exposure stay locked until you change them. To have a tap set only focus or only exposure, change **Tap** in the Focus tab.
- The **grid** shows rule-of-thirds lines and a crosshair in the centre, for aiming.
- **Shake dot** (top left): how much the phone and scope are moving right now. **Green** = still, **amber** = settling, **red** = shaking. Wait for green before shooting, or use **Steady**. The dot uses the phone's motion sensor **and the picture itself**: a scope trembling in a light breeze moves the picture too little for the sensor to notice, but the app sees the picture move. The dot then shows whether that movement would **blur a photo at your shutter speed**: the same tremor can be green at 1/300 s and amber at 1/30 s. A sudden jump of the picture (a bump) shows red.
- **REC 0:12** (red, top left): a video is recording, with its length so far.
- **ARMED** (yellow, top left): the [motion trigger](#shoot) is waiting for something to move. It turns into an orange **PAUSED** while the phone, or the whole picture, is moving (a bump, wind on the tripod); the trigger ignores that and starts watching again a second after things are still.
- **Enhanced / Original**: the small round **wand** button in the strip below the picture (in full screen, in the button row), shown only when a [picture adjustment](#picture-adjustments) is on. Tap it to switch the live picture between the adjusted look (**Enhanced**: the wand filled yellow) and the plain camera image (**Original**: the wand outlined). Tap back and forth to compare. It is **one setting for both phones**: switching it on either phone switches both, so the remote always shows what the camera phone shows. It only changes what you see: saved photos always get the adjustments. Leave it on Original if you'd rather judge focus and exposure on the plain image, or to save battery. While the camera phone is hot the wand is greyed with a small thermometer and can't be switched until it cools.
- **Nothing covers the photo** if it can be helped: status, warnings, messages and the wand sit in the strip below the picture. Only in full screen, where there is no room, do they appear on the picture: small, at its top edge, warnings as icons (tap one to read it), messages for 2 seconds.

### The loupe

The loupe enlarges part of the picture 4×, so you can judge focus. Turn it on with the **magnifier** button (top right, or at the bottom in full screen).

- **Choose the area:** **drag** on the picture to move the enlarged area anywhere in the frame. The picture follows your finger, as when you move a zoomed-in photo. It stops at the edges of the frame.
- **Back to the centre:** **double-tap** the picture.
- **Where you are:** a small box at the bottom left of the picture shows the whole frame, with a **yellow rectangle** marking the enlarged area.
- **Only on the picture:** the loupe, its box and its label stay inside the picture, in normal and full screen. Taps and drags beside or around the picture do nothing. Switching tabs, opening More…, full screen or turning the iPad never moves the area you chose.
- **Focus:** a **tap** in the loupe focuses (and sets the exposure) at exactly that spot in the frame, marked with a yellow square. Dragging never changes the focus.
- **Peaking works in the loupe too** (see [Focus](#focus)): the red outlines are worked out from the enlarged area at full detail, which is where they help most through a scope.
- Each phone has its own loupe, and each remembers its area, also after the app is closed. The camera phone's loupe only changes what you see; the remote's loupe asks the camera phone for that area without scaling it down (see [the remote](#using-a-second-iphone-as-a-remote)).

**Control panel** — see below.

## The control panel

The panel has five tabs: **Focus**, **Expo** (exposure), **Colour**, **Zoom** and **Shoot**. The **timer** and **shutter** sit underneath and are always visible.

The panel is **the same height on every tab**, so the picture above it keeps one size and place: the loupe, the grid and a tap land on the same spot whichever tab is open. The Colour and Shoot tabs keep their less-used settings in a **More…** card. It opens over the lower part of the screen; close it with **Done**, a swipe down or a tap outside. A **yellow dot** on **More…** means a setting inside is not at its usual value (for example RAW on), so a hidden setting is never forgotten.

### Focus

| Control | What it does |
|---|---|
| **Focus slider** | Sets focus by hand. Left is closest, right is furthest. The number is the lens position, from 0 to 1. Focus set by hand (slider, **−**/**+**, **∞**) stays put when you tap the picture: a tap then only sets the exposure at that spot, and **"Manual focus kept"** shows. Press **Auto** or **AF centre** to focus by tapping again. |
| **−** / **+** | Moves focus by a very small step, for fine-tuning. |
| **∞** | Moves focus to the far end of its range. Through a scope, the sharpest point is often *near* this end but not exactly at it, so check with the loupe. |
| **AF centre** | Focuses once on the centre, then locks. |
| **Auto** | Goes back to continuous automatic focus and exposure. |
| **Tap** | What a tap on the picture (or in the loupe) sets at that spot: **Focus + expo** (the default), **Focus** only, or **Expo** (exposure) only. One setting for both phones, kept across launches and saved in configurations. Focus set by hand is never moved by a tap. |
| **Peaking** | Outlines the **sharpest edges** of the live picture in **red**, so you can see what is in focus. Turn focus slowly: the red gathers on the subject as it comes into focus, and a blurred picture shows little or no red. It only changes what you see, **never the photo**. Each phone (camera phone, remote, iPad) has its own Peaking choice, kept after the app is closed (not saved in configurations), and works it out from its own picture. Also in full screen (the **crosshair** button) and in the loupe. In night mode the red outlines get a dark edge, so they stand out on the red screen. |

### Exposure

Choose **Auto** or **Manual** at the top.

**Auto**
- **EV slider:** makes the picture brighter (+) or darker (−) while the app keeps controlling exposure. Use it when a bright sky or dark plumage fools the meter.
- **EV 0:** resets brightness.
- **Metering** (the symbol beside the EV slider): what the exposure is measured on. **Whole picture** (default: in Scope the image inside the eyepiece circle, never the black edge; in No scope the phone's own metering), **Centre-weighted** (mostly the middle), **Spot (tap point)** (a small spot where you last tapped, the centre until then), **Protect highlights** (darker, step by step, until hardly anything is blown: white birds, the Moon). Each mode (Scope, No scope) remembers its own, and configurations keep it.
- **Lock AE / Unlock AE:** freezes the current exposure.
- The grey text shows the shutter speed and ISO the camera is using right now.
- **Slowest:** the slowest shutter speed auto exposure may use: **Any** (the camera chooses), **1/250**, **1/500** or **1/1000** s. For birds in flight or other moving subjects, choose 1/1000: the camera then raises ISO instead of slowing the shutter, so movement is frozen at the cost of a little more grain. In dim light the picture can come out darker if the ISO is already at its highest. Kept across launches and saved in configurations.

**Manual**
- **Shutter:** how long each exposure lasts, from very fast (1/8000 s or so) up to 1 second. Each step along the slider is an equal change in brightness. Faster speeds freeze movement and scope shake.
- **ISO:** the sensor's sensitivity. Higher ISO is brighter but noisier.

Tip: switching to Manual starts from whatever Auto was using, so let Auto find a good exposure first, then switch over and adjust.

### Colour

The Colour tab has two views. Switch between them with **White balance | Picture** at the top.

#### White balance

Choose **Auto**, **Lock** or **Manual**.

| Mode | What it does |
|---|---|
| **Auto** | Adjusts colour continuously. Shows the colour temperature it measured. |
| **Lock** | Keeps the current colour, so it doesn't change between shots. |
| **Manual** | Opens the **More…** card with **Temp** (the colour temperature in kelvin: lower is bluer, higher is warmer/yellower) and **Tint** (between green − and magenta +). |

Tip: many scopes add a slight colour cast. Set Auto on a neutral subject, switch to **Lock**, and every shot in the session will match.

#### Picture adjustments

**Haze** is on the tab; **Detail**, **Contrast**, **Shadows** and **Highlights** are in the **More…** card (the tab shows their values). These are applied to **every saved photo**. With the live picture set to **Enhanced**, you see them while you aim. They are remembered between sessions, and photo details (camera, time, exposure) are kept. justScope doesn't ask for your location, so its photos have none.

| Setting | What it does |
|---|---|
| **Haze: Off / Low / High** | Removes the grey-blue veil that humidity and sea air put over distant subjects, and restores contrast. **Low** suits most days; **High** suits heavy haze. |
| **Detail** (0–10) | Sharpens fine detail, with a matching amount of noise reduction so grain isn't sharpened too. Start around 3–5. It can't recover detail the scope or the air never delivered (see [Troubleshooting](#troubleshooting) for soft photos). |
| **Contrast** (−5 to +5) | More or less difference between dark and bright. |
| **Shadows** (0–10) | Brightens dark areas, such as a bird in shade, without brightening the sky as much. |
| **Highlights** (0–10) | Pulls back bright areas, such as sky, white feathers or sunlit water, to bring back detail. |

Set everything back to 0 and Haze to Off to save photos untouched. If you also want an untouched copy of each adjusted photo, turn on **RAW** in the Shoot tab.

Sharpening shows best in the photo itself: check it on the remote's last-photo review at **Centre 100%**. On the live picture it looks only roughly right.

### Zoom

- **Zoom slider** from 1× up to the camera's limit (at most 15×), plus **1×, 1.5×, 2×, 3×, 4×** buttons.
- Zoom in until the dark ring (vignette) from the eyepiece is gone. **3–4× is the sweet spot.** Measured on real digiscoped photos of the same scene, compared over the same area: fine detail rose with zoom up to 3–4× (1× 29%, 2× 88%, 3× 97%, 4× 100%), so zooming there captures more than cropping a 1× photo later. Beyond 4× it only enlarges and gets slightly softer (7.5× 90%, 15× 84%).

### Shoot

On the tab: **Mode** with **More…** beside it, the **Repeat** row, and **Trigger** with the **Armed** button. In **More…**, you can set RAW and video stabilization, and adjust burst size or Fast shutter in the corresponding mode.

| Setting | What it does |
|---|---|
| **Mode: Single** | One photo per press. If the phone moved while the photo was taken, it says **"Moved during the shot – may be blurred"**, so you know to take another. |
| **Mode: Burst** | Takes a series of photos, then ranks them by sharpness and movement. The shutter shows the shot count while it runs. |
| **Burst** in **More…** | Set the number taken (5 to 30, default 10) and the number kept (1 to 10 or **Keep all**). A burst that keeps many photos may hold the shutter while those photos save. The settings persist across launches and in configurations. |
| **Fast shutter** in **More…** | In Single mode, reduces processing so the next non-RAW photo can follow sooner. Pictures may have slightly more grain. The setting persists across launches and in configurations. |
| **High-speed burst** in **More…** | Takes lower-resolution frames from live view. Turn it off to take full-resolution burst photos. Both modes use the selected shot and keep counts. |
| **Bracket** in **More…** | In Single, each press takes **3 or 5 photos** at different exposures: the metered one first, then darker and brighter by the **Step** (⅓, ⅔, 1 or 2 EV). For backlit birds and bright skies; pick the best later or merge them. Each photo is saved on its own, and its setup record says which bracket it belongs to and its EV. No RAW. Off by default; kept per mode and in configurations. |
| **Pre-capture** in **More…** | In Single and Burst, keeps up to two seconds of live frames in memory and saves them when you shoot. The setting is off by default. |
| **Mode: Stack** | Takes 12 photos with focus, exposure and colour held fixed, drops the 3 blurriest, lines the rest up and **combines them into one photo with much less grain** (roughly a quarter of a single shot's, in tests) and almost the same sharpness. Best for still subjects in dull light or at higher ISO. Motion can make the result blurred or doubled. Frames that moved too far are left out, and frames taken while the phone or the picture was moving are ranked lower. The shutter shows the frame count, then “Combining…”. Only the combined photo is saved. |
| **Photo / Video** (on the picture, bottom left) | One tap between photos and video, on the camera phone and every remote. **Video** picks Video mode; **Photo** goes back to the photo mode you used last (Single, Burst, Stack or Lucky). It can't change while recording or during a Repeat run. |
| **Mode: Video** | The shutter **starts and stops a video**: its centre is red, and it becomes a red square while recording. **REC** and the running time show on both phones, with a **sound level** bar when sound is on (amber when loud, red when too loud). Picture adjustments are applied to the video too. The video is the middle **16:9** part of the picture; the rest is shaded while you film. Videos are saved to **Photos** on the camera phone. If the camera is interrupted (a call, leaving the app), the recording is stopped and saved. |
| **Video settings** (Shoot → More… in Video mode) | **Resolution** 720p, 1080p or 4K; **Frame rate** 24, 25, 30 or 60 (only what the camera can do at that size; on iPhone 12 and 13, 4K goes up to 30); **Sound** on or off (off by default; the first time asks for the microphone), and the **Microphone** when an external one is attached; **Stabilisation** Off, Standard or Cinematic (Off by default in Scope, since the scope is on a tripod; Standard in No scope). Below: about how many MB a minute and how much time fits on the phone. A choice the camera can't do is said there ("This camera records 4K at 30 fps …"). Settings can't change while recording. |
| **Manual settings while recording** | If you set the exposure, white balance or focus by hand, the video keeps them: the camera won't drift back to automatic. A shutter slower than one frame is shortened to it (1/30 s at 30 fps), and it says so. Auto exposure, auto white balance and tap to focus wait until you stop recording; changing the manual values themselves still works. |
| **Phone warm** (amber, Video mode) | Before iOS slows the camera down: 4K, 60 fps or Cinematic on a warming phone. 1080p at 30 fps is cooler. Hot and too hot are warned as before. |
| **Repeat** | Takes a **series** in the current mode (Single, Burst or Stack) at a regular interval, for a nest, a feeder, changing light or the Moon rising. Tap the row to set it up (see [Repeat](#repeat) below). Not available in Video mode. |
| **Trigger: Off / Low / Med / High** | The **motion trigger**: shoots by itself when something moves in the middle of the picture, such as a bird landing. **Low** needs a large or moving subject; **Med** reacts to a bird-sized object; **High** to small ones. Changes in brightness (clouds, auto exposure) and camera grain don't set it off. |
| **Armed** | Turns the motion trigger on (a yellow **ARMED** shows on both phones). It tells the phone or scope moving apart from something moving in the scene: it pauses for a second after any movement the motion sensor feels, cancels out a shift of the whole picture, ignores scattered edge flicker from wobble, and only counts a solid patch that changed. A bumped scope, wind wobble or a sudden change of light doesn't set it off. It takes the current mode (a photo, burst, stack, or a **10-second video**), says **"Motion detected"**, then waits 5 seconds before it can fire again. |
| **RAW (DNG) too** | Saves a RAW file alongside each photo, for editing later in Lightroom, Photos or similar. RAW keeps far more detail in bright and dark areas. It is the **full, unzoomed, unprocessed** frame, so picture adjustments and zoom don't apply to it. Works in **Single** and **Repeat**, in **Burst** (each kept photo has its RAW, bursts of up to 10 photos, at 1×) and in **Stack**, where the combined photo is also saved as a **16-bit TIFF** (`…_16bit`) for stretching faint detail later. **Zoomed in** (Scope), iOS can't take RAW, so the app takes the photo as you framed it and then a RAW of the **whole sensor at 1×** straight after (the picture shows 1× for a moment); in No scope a zoomed photo is saved without RAW. Not in Lucky or Video. RAW, the TIFF and full resolution are skipped, with a message, when storage would drop under 1 GB. Design: `Design/RAW-And-High-Resolution.md`. |
| **RAW kind** (Pro iPhones only) | **Bayer** (the sensor's own data, about 12 MB, 1× only) or **ProRAW** (Apple's processed RAW, about 25 MB, works zoomed and in No scope). Shown only on phones that have both. |
| **Resolution** / **Full resolution** (48 MP iPhones only) | Single photos at the sensor's full resolution (e.g. 48 MP) instead of the standard 12 MP: a size choice in No scope; in Scope a switch, with the note that through a scope it adds size, not detail. Burst and Stack always use the standard size. Shown only on phones with a larger sensor; the iPhone 12 and 13 have 12 MP sensors. |

Haze and the other picture adjustments are in **Colour → Picture**. Tip: turn on **RAW** as well. You then get the adjusted photo straight away, and an untouched RAW file if you want to redo it by hand.

#### When Burst and Stack pay off

- **Burst** picks the best of 10, so it only helps when the 10 differ: a **slower shutter** (about 1/60 s or longer), **gusts**, or a scope that hasn't settled. On a firm mount with a fast shutter (1/250 s or faster) every photo is equally sharp; measured on a real scope in a breeze, 12 photos differed in sharpness by less than 1%.
- **Stack** helps whenever the subject keeps still: it removes grain and keeps the detail. In the same test, a Stack kept all of a single photo's detail with about a third of the grain, and it lines up the small tremor of the scope by itself.
- **Heat shimmer** bends each photo slightly differently. With a fast shutter, Stack averages the bending out; patch-by-patch alignment was tried and gave nothing more (see "How it works").
- **The shake dot** tells you which case you are in: green at your shutter speed means the scope's movement won't blur a photo.

#### Repeat

Tap **Repeat** in the Shoot tab to set it up, on either phone:

| Setting | What it does |
|---|---|
| **Repeat** | On: the shutter starts a series, and becomes a red **Stop** square while it runs. Off: the shutter takes one shot as usual. |
| **Every** | Time between shots: 1 s, 2 s, 5 s, 10 s, 30 s, 1 min, 5 min, 15 min, or **Custom** (1 second to 60 minutes). |
| **Stop: after a number of photos / after a length of time** | Whichever comes first. At least one is always on, so a series can't run forever. |
| **Stop at battery** | Off, 10%, 20%, 30% or 50%: the series ends when the **camera phone's** battery falls that low. The screen stays on during a series, so long ones use battery. |
| **Make a timelapse video** | When the series ends (for any reason, including Stop), its photos are also joined into a video, saved next to them. **Photos per second** sets how fast it plays: 10, 15 or 30. |

While a series runs, both phones show a blue line such as **"Repeat 3 of 30 · next 0:07 · 82%"** (photos taken, time to the next shot, battery). Every photo is saved as it is taken, so stopping early loses nothing. The timer counts down before the **first** shot only; **Steady** waits for the scope to be still before **every** shot. If one shot takes longer than the interval (a Stack, say), the next follows as soon as it can. Repeat and the motion trigger exclude each other: starting a series switches the trigger off, and arming the trigger ends a series. Leaving the camera screen or an interruption (a call) ends the series and still makes the timelapse.

### Timer and shutter

- **Off / 2s / 5s:** the delay between pressing the shutter and the photo being taken. Use 2s or 5s whenever you touch the camera phone, so the scope stops shaking first. A large countdown appears on screen.
- **Steady** (the ✋ hand symbol, last in the timer): after you press the shutter, the camera phone waits until the scope has **stopped moving** (still for about half a second), then shoots. It watches both the motion sensor and the picture, so it also waits out small trembling the sensor can't feel; if the picture has too little detail to judge (blank sky), the sensor decides alone. This is usually faster and more reliable than a fixed timer. The same hand symbol shows on the shutter while it waits. If things never settle, it shoots anyway after 15 seconds and tells you ("Picture never fully steady" when it was the picture that kept moving: try a faster shutter).
- **Shutter button:** takes the photo. It is ready again as soon as the camera has taken the picture: adjusting and saving carry on behind it, in the order taken, and a small yellow number on the shutter shows how many are still being saved. It turns grey only while counting down, waiting for steady, taking a burst's or stack's frames, combining a stack, or when 6 photos are already waiting to be saved.
- **Volume buttons** also act as the shutter, and so do cheap Bluetooth shutter clickers, which press "volume up". The timer applies.
- Photos are saved to **Photos** at the camera's full resolution, with the flash always off.

## Taking a photo

A routine that works well:

1. Find and centre the subject through the scope, with the phone mounted.
2. **Zoom** until the dark ring disappears, ideally 3–4×.
3. **Tap the subject** to focus and lock exposure. On a remote, tap the live picture.
4. Turn on the **loupe**, drag it onto your subject (or tap there to focus) and check the focus. If it isn't sharp, use the **Focus slider** or **−/+** to fine-tune.
5. If the picture is too bright or dark, adjust **EV**. For moving subjects, use **Manual** with a faster shutter.
6. Optionally **Lock** the colour.
7. Turn the loupe off and shoot with the timer set to **Steady** (✋), using the volume button or the remote.
8. For distant subjects, use **Burst** so the app keeps the sharpest shots, and set **Haze** (Colour → Picture) to Low or High. For a still subject in dull light, use **Stack** instead for a cleaner, less grainy photo.
9. On the remote, tap the **last-photo thumbnail** and check **Centre 100%** to confirm it's sharp before moving on.

**Waiting for a subject** (a perch, a nest, a feeder): frame the spot, focus, then in **Shoot** choose a **Trigger** sensitivity (start with **Med**) and turn on **Armed**. Leave the scope untouched. When something moves in, justScope takes the current mode by itself; **Video** records 10 seconds.

**A video, then the best moment as a photo:** tap **Video** on the picture, choose the size and frame rate in **Shoot → More… → Video settings**, set the exposure by hand if the light is steady, and record. In **Review**, open the video: **◀ ▶** step one frame at a time, the slider scrubs, and **Save this frame as a photo** saves the frame shown at the video's full size, with the video's setup record and location.

**A series or timelapse** (activity at a nest, light changing, the Moon rising): frame and focus, set **Repeat** (for example every 10 s, 60 photos, timelapse on), set the timer to **Steady** so each shot waits for the scope to be still, and press the shutter once. Press it again (now a red square) to stop early.

## Framings and configurations (Setups)

Save your settings once and bring them back with one tap, for each scope, eyepiece and phone adapter you use.

- A **configuration** is a named copy of every setting the camera phone keeps: zoom, focus, exposure, EV, white balance, mode, RAW, Stabilize video, the trigger and Armed, all Repeat settings, picture adjustments, Enhanced/Original and night mode. Screen off is not included, nor per-phone choices such as grid, exposure warnings, timer, loupe and full screen.
- A **framing** describes a physical setup: a name, five details (by default **Scope**, **Eyepiece**, **Magnification**, **Adapter** and **Notes**) and the configuration it uses. Several framings can use the same configuration.

Tap **Setups** in the top bar, on the camera phone or the remote. The sheet shows:

| Section | What you can do |
|---|---|
| **In use** | The framing and configuration in use, the framing's details, and **changed** (with what changed) if you've changed a setting since the configuration was loaded. Problems show here in orange, for example a framing whose configuration no longer exists. |
| **Framings** | Tap a framing to use it: its details show on both phones and its configuration is loaded. **⋯** → **Edit…** (name, details, configuration) or **Delete…**. **New framing…** adds one, linked to the configuration in use. |
| **Configurations** | Tap one to load it. **Save current settings as new…** saves everything under a new name; the configuration in use stays as it is. **⋯** → **Save current settings here…** (asks first), **Rename…** or **Delete…**. |
| **Framing fields** | Rename the five details for every framing (for example **Magnification** → **Power**). Each framing keeps its values. |
| **Photos** | **Record setup in photos** (on unless you turn it off): every photo and video gets a short caption, shown in Photos under **Info**, such as *justScope · Stack 9 of 12 · Steady · Framing "Railing east" · Config "Daylight 1x" (changed) · 1/332 s ISO 32 · zoom 1.0×*, plus every setting in full for photo tools: framing and its details, configuration and what changed, mode, what took it (shutter, remote, timer, Steady, motion trigger and its sensitivity, Repeat shot and interval), focus, exposure, colour, zoom, picture adjustments, how steady it was, heat and battery, and the app version. **It travels with the photo when you share it**: turn it off first if your framing names say where you were. It records no location: that is the separate **Location** switch below. The names you typed go only into your own photos and videos, never into the app's log: there they appear as ‹text 1›, ‹text 2›. |
| **Location** | **Record location and direction** (off unless you turn it on; separate from **Record setup in photos**): every photo and video gets where it was taken (GPS position and GPS altitude, shown on the map in Photos), the compass direction the scope points and its angle above the horizon. Turning it on asks the camera phone for location access once; the position needs **Precise Location** on. If you take location access away later, justScope stops recording the position at once. Without location access, the direction (magnetic north) and the angle are still recorded. A line under the switch says what it is doing, for example **Waiting for a position fix…**. Outside temperature is not recorded: no weather source is set up. **Anyone you share a photo with can see where it was taken.** |

Good to know:
- **Action** is a ready-made configuration for moving subjects, added once: Burst of 15 keeping the 3 sharpest, Fast shutter on, Slowest 1/1000 s with automatic ISO, continuous automatic focus, a tap that sets focus only, and the timer off. Load it, adjust what you like, and save it under your own name. justScope never replaces a configuration of yours called Action, and doesn't add it again if you delete it.
- A configuration also keeps the **timer** (Off, 2s, 5s or Steady) of the phone you saved it from. Loading it sets the timer of the phone you pressed Load on; the other phone keeps its own. If your timer differs from the configuration's, the sheet shows **changed: timer**. Configurations saved before this version have no timer and leave yours as it is.
  - Known limit: if you load a configuration from one remote and then connect a different remote (for example the iPad after the iPhone) without restarting the camera phone's app, the newly connected remote also takes that configuration's timer once.
  - Known limit: the remote remembers which load it last applied, so that reconnecting doesn't apply it again. This adds one small entry to the remote's saved settings.
- Loading a configuration changes nothing that's saved. Change a setting afterwards and the configuration stays as it was; the sheet shows **changed** until you save over it or load another.
- Renaming a configuration updates the framings that use it. Deleting one keeps its framings; they show **"… not found"** and load nothing until you pick another configuration.
- After loading, justScope checks the camera really took every setting. If not, it says which one (for example **"the camera did not take focus"**); load it again.
- Loading waits while a photo, video or Repeat run is in progress.
- Both lists are kept on the camera phone, so they are the same whichever remote you use, and they survive app updates.
- **Record setup in photos** and **Record location and direction** are kept on the camera phone on their own, not in configurations, so loading a configuration never turns them on or off.
- The direction is where the camera points, measured by the camera phone's compass. A metal scope, tripod or adapter can pull the compass off by several degrees.

## Using a second iPhone as a remote

With a remote, you do everything from a second iPhone, including watching a live picture, so the phone on the scope is never touched.

**Setting up**

1. Install justScope on both phones.
2. **Camera phone** (on the scope): open justScope and leave it on the camera screen.
3. **Remote phone:** open justScope, tap **⋯**, then **Use this phone as remote**.
4. Allow **Local Network** access on both phones the first time they ask.
5. Within a few seconds the remote shows the live picture, with **"Camera: iPhone 12"** (the camera phone's model) in its top bar, so you can check it's the phone on your scope. A green antenna appears on both phones.

**On the remote**

- **Live picture** from the camera phone, about 10 frames per second. It's a lower-quality preview; the photo itself is full quality.
- **Tap the picture** to focus and set the exposure at that spot (with focus set by hand, only the exposure; focus stays).
- **Magnifier button (loupe):** the camera sends **a quarter of the frame each way, not scaled down**, so focus can be judged properly. **Drag** to move it anywhere in the frame, **double-tap** to bring it back to the centre, and **tap** to focus at that spot; the small box at the bottom left shows where the loupe is (see [The loupe](#the-loupe)). The remote remembers the loupe and its area and sends both to the camera phone each time they connect. Tap the magnifier again for the whole picture. If the camera phone has an older version of justScope, the loupe shows the centre only and the remote says so: update both.
- **Enhanced / Original** wand (below the picture, when a picture adjustment is on): switches the live picture between the adjusted and the plain image, on **both phones** (the same setting as the camera phone's). Greyed with a thermometer while the camera phone is hot.
- **Phone warnings** about the **camera phone** (too hot, battery, storage, not saved, camera paused) show on the remote too, so you know without walking to the scope. Closing one with **×** closes it on both phones. See [Phone warnings](#the-camera-screen).
- **Full-screen button** (two diagonal arrows): the camera's picture fills the remote's screen, with buttons to leave full screen, the loupe and the shutter. Tap to focus still works. If the connection drops, the remote leaves full screen.
- **⋯ → Grid** shows or hides the grid. **⋯ → Use this phone as camera** switches the phone back to being the camera.
- The **status line** shows whether focus, exposure and colour are locked, plus the shutter speed, ISO and colour temperature.
- The **control panel** is the same as on the camera: Focus, Expo, Colour, Zoom, Shoot, timer and shutter.
- The remote's timer starts at **Off**, because pressing the remote doesn't shake the scope. **Steady** works from the remote too: the camera phone waits until it is still.
- The **shake dot**, **REC** and **ARMED** show the camera phone's state on the remote too. Videos are started and stopped from the remote's shutter, and the motion trigger is set and armed from the remote's Shoot tab. **Repeat** is set up, started and stopped from the remote too, and its progress line (with the camera phone's battery) shows on both phones.
- **Last photo:** after each shot, a thumbnail appears next to the shutter. Tap it to see the photo. **Whole photo** shows all of it; **Centre 100%** shows the middle at full resolution (drag to look around), so you can check sharpness without touching the scope phone. For a burst, it shows the sharpest shot; for a stack, the combined photo.
- **Exposure warnings** and **Night mode** in the ⋯ menu work on the remote's picture too.
- **Camera phone screen off** (⋯ menu on the remote, or **Screen off** in the camera phone's ⋯ menu): blacks out the camera phone's screen at the lowest brightness while you work from the remote, to save its battery. Photos, video, Repeat, the motion trigger and the remote's picture keep working. To see the camera phone's screen again (for example to re-aim the scope), **tap it anywhere**, or switch it back on from the remote. Its normal brightness comes back. The setting is remembered.
- Messages such as **"Saved to Photos"** appear on the remote too. The photos are saved on the **camera phone** unless you choose otherwise: see [Choosing where photos are saved](#choosing-where-photos-are-saved).

**Connection notes**

- No Wi-Fi network or internet is needed. The phones connect to each other directly, as AirDrop does.
- Keep **Wi-Fi and Bluetooth switched on** in Control Center on **both** phones. They don't need to be joined to a network. Airplane mode is fine as long as you turn Wi-Fi and Bluetooth back on.
- The range is similar to AirDrop, roughly 10–30 m in the open.
- While connecting, the remote shows **"Connecting to iPhone…"**, with the attempt number from the second attempt on. On a shared Wi-Fi network it connects in under a second. Without one it usually takes 3–4 seconds, but an attempt sometimes hangs for about 10 seconds before the next one is tried.
- One remote can be connected at a time. Any nearby phone running justScope as a remote can connect, so close the app on phones you don't want connected. A second remote (phone or iPad) shows **"The camera phone is connected to another remote"** with that remote's name, and connects by itself once the first one closes justScope (it checks every 10 seconds).

## Using an iPad as the remote

An iPad works as the **remote only**: its larger screen gives a big live picture for watching and framing. The camera is always an iPhone on the scope.

- Install justScope on the iPad the same way as on a phone (TestFlight link, or build it yourself). It opens straight into the remote screen; it never asks for camera access and has no "Use this phone as camera" option.
- Open justScope on the camera iPhone, keep the iPad close with **Wi-Fi and Bluetooth on**, and it connects as a phone remote does.
- Everything on the remote works the same: live picture, tap to focus, loupe, full screen, the control panel, Setups (framings and configurations), video, Stack, Repeat and the motion trigger. On the iPad the picture fills the screen and the controls keep a comfortable width in the middle.
- The iPad works **upright or on its side**, full screen. Upright, the picture is above the controls; on its side, the picture is on the left and the controls on the right. Both devices must run the **same version** of justScope.

## Using a Mac as the remote

A Mac with an Apple chip can be the **remote** of the iPhone on the scope, with a large live picture in a window you can resize. It never uses the Mac's own camera. The same Mac app also reviews and edits your photos.

**Choosing Remote or Review**

- The first time you open justScope on the Mac, it asks **How do you want to use justScope on this Mac?** Click **Remote** to control an iPhone camera, or **Review** to look through and edit photos.
- The Mac remembers your choice. To switch later, use the **View** menu: **Remote: Control an iPhone Camera** (⌘1) or **Review and Edit Photos** (⌘2). On the remote screen, **⋯ → Review and edit photos** switches too.

**Connecting**

1. Open justScope on the camera iPhone and leave it on the camera screen.
2. On the Mac, choose **Remote**. Keep the iPhone close, with **Wi-Fi and Bluetooth on** on both.
3. The first time, macOS asks whether justScope may find devices on your local network: click **Allow**. If you clicked **Don't Allow**, the remote says **Local network access is off for justScope**: open **System Settings**, click **Privacy & Security**, click **Local Network**, switch **justScope** on, then quit and reopen justScope.
4. The top bar shows **Camera: iPhone 12** (the camera's model). On the iPhone the remote shows by the Mac's model, for example **MacBook Pro 16-inch**.

**On the Mac remote**

- Everything works as on the [iPad remote](#using-an-ipad-as-the-remote): live picture, the control panel, Setups, loupe, full screen, video, Stack, Repeat and the motion trigger. The picture is on the left and the controls on the right; make the window larger for a larger picture, or use the green button for full screen.
- **Mouse or trackpad:** click the picture to focus there. With the loupe on, drag to move it, double-click to centre it, click to focus at that spot. Press and hold works with the mouse button held down. Sliders are dragged as usual.
- **Keyboard** (also in the **Remote** menu):

  | Key | Does |
  |---|---|
  | **Space** | Take a photo (as the shutter button; the remote's timer applies) |
  | **L** | Loupe on or off |
  | **←** / **→** | Focus one step closer / farther (as **−** / **+** in the Focus tab) |
  | **⇧⌘F** | Full-screen picture on or off |
  | **Esc** | Close the open sheet |
  | **⌘1** / **⌘2** | Remote / Review |

- **Photos saved on the remote** (⋯ → **Save photos on: Remote** or **Both**) go into the **Mac's Photos library**. macOS asks once for permission to add photos; if it was refused, the remote says so with **Open System Settings** (**Privacy & Security › Photos › justScope**).
- The Mac's display stays on while the remote is open. A battery warning shows only when the Mac runs on its battery and it is low, never on mains power.

<details>
<summary><strong>Česky: Mac jako ovladač</strong></summary>

Mac s čipem Apple může být **ovladačem** iPhonu na dalekohledu, s velkým živým obrazem v okně, jehož velikost můžete měnit. Vlastní kameru Macu nikdy nepoužívá. Stejná aplikace pro Mac také slouží ke kontrole a úpravám fotek.

**Volba Ovladač nebo Kontrola**

- Při prvním otevření justScope na Macu se aplikace zeptá **Jak chcete justScope na tomto Macu používat?** Klikněte na **Ovladač** pro ovládání iPhonu s kamerou, nebo na **Kontrola** pro procházení a úpravy fotek.
- Mac si volbu zapamatuje. Přepnout ji můžete v nabídce **Zobrazení**: **Ovladač: ovládat iPhone s kamerou** (⌘1) nebo **Kontrola a úprava fotek** (⌘2). Na obrazovce ovladače přepíná také **⋯ → Kontrola a úprava fotek**.

**Připojení**

1. Otevřete justScope na iPhonu s kamerou a nechte ho na obrazovce kamery.
2. Na Macu zvolte **Ovladač**. Mějte iPhone blízko, se zapnutou **Wi-Fi a Bluetooth** na obou zařízeních.
3. Poprvé se macOS zeptá, zda smí justScope hledat zařízení v místní síti: klikněte na **Povolit**. Pokud jste klikli na **Nepovolit**, ovladač ukáže **Přístup k místní síti je pro justScope vypnutý**: otevřete **Nastavení systému**, klikněte na **Soukromí a zabezpečení**, pak na **Místní síť**, zapněte **justScope** a justScope ukončete a znovu otevřete.
4. Horní lišta ukáže **Kamera: iPhone 12** (model iPhonu s kamerou). Na iPhonu se ovladač zobrazí podle modelu Macu, například **MacBook Pro 16-inch**.

**Na ovladači v Macu**

- Vše funguje jako na [iPadu jako ovladači](#using-an-ipad-as-the-remote): živý obraz, ovládací panel, Nastavení (záběry a konfigurace), lupa, celá obrazovka, video, Stack, Repeat i spouštění pohybem. Obraz je vlevo a ovládání vpravo; větší okno dá větší obraz, zelené tlačítko přepne na celou obrazovku.
- **Myš nebo trackpad:** kliknutím do obrazu zaostříte na dané místo. Se zapnutou lupou ji tažením posunete, dvojklikem vrátíte do středu a kliknutím zaostříte na dané místo. Podržení funguje s podrženým tlačítkem myši. Posuvníky se táhnou jako obvykle.
- **Klávesnice** (také v nabídce **Ovladač**):

  | Klávesa | Funkce |
  |---|---|
  | **Mezerník** | Vyfotit (jako spoušť; platí časovač ovladače) |
  | **L** | Zapnout nebo vypnout lupu |
  | **←** / **→** | Zaostřit o jeden krok blíž / dál (jako **−** / **+** na kartě Ostření) |
  | **⇧⌘F** | Obraz přes celou obrazovku |
  | **Esc** | Zavřít otevřený panel |
  | **⌘1** / **⌘2** | Ovladač / Kontrola |

- **Fotky ukládané na ovladači** (⋯ → **Ukládat fotky na: Ovladač** nebo **Obojí**) se ukládají do **knihovny Fotek v Macu**. macOS se jednou zeptá na povolení přidávat fotky; pokud bylo odmítnuto, ovladač to oznámí s tlačítkem **Otevřít Nastavení systému** (**Soukromí a zabezpečení › Fotky › justScope**).
- Displej Macu zůstává zapnutý, dokud je ovladač otevřený. Upozornění na baterii se ukáže jen tehdy, když Mac běží z baterie a ta je téměř vybitá, nikdy při napájení ze sítě.

</details>

## Siri and Shortcuts

*Build 5, in development.* You can control the camera by voice with Siri, from the Shortcuts app, and from Spotlight. Say the command to **either phone**: on the camera phone it acts directly; on the remote (iPhone or iPad) it goes to the camera phone over the link, exactly like a tap on the remote.

Things you can say (say "justScope" as one word):

| Say | What happens |
|---|---|
| "Take a photo with justScope" | A photo in the current mode (Single, Burst or Stack), like the shutter button |
| "Start video in justScope" / "Stop video in justScope" | Starts a video (switching to Video mode if needed) or stops it |
| "Start Repeat in justScope" / "Stop Repeat in justScope" | Starts or stops interval shooting with your Repeat settings |
| "Arm the justScope motion trigger" / "Disarm …" | The camera shoots when something moves (sensitivity Medium if it was off) |
| "Set justScope to Stack" (Single, Burst, Stack, Video) | Changes the mode |
| "Set the zoom in justScope" | Siri asks for the zoom, for example "4" |
| "Focus justScope at infinity" / "… on the centre" / "… auto" | The ∞, AF centre and Auto focus buttons |
| "Set justScope exposure to plus 1" (or minus 1, plus half, auto, …) | Exposure compensation; "auto" means auto exposure at EV 0 |
| "Load Moon in justScope" | Loads a saved configuration by its name |
| "justScope status" | Reads battery, temperature, storage, the connection and the current settings. Changes nothing |

In the **Shortcuts** app, justScope's actions also include an exact exposure compensation (−3 to +3), a timer or "when steady" for photos, videos and Repeat, and **Select Framing** by name. Each action returns its answer as text, so a shortcut can pass it on, for example to a note or to an assistant app.

What to expect:
- **justScope opens** when you use a command (the camera has to be running), and the phone must be **unlocked**. On a locked phone, Siri asks you to unlock first. If justScope was closed, the command waits for the camera to start (up to 15 seconds), or on a remote for it to find the camera phone (up to 25 seconds), then carries on.
- Siri **says what changed**, for example "Zoom 4.0× (was 2.0×)", and the camera phone shows it briefly on screen. If nothing changed, Siri says why, for example "Recording video – say Stop video first" or "No configuration called “Moom”. Saved: “Moon”, “Birds”".
- **Long photos** (a timer, "when steady", a stack) don't keep Siri waiting: after a few seconds Siri says "Stack started. I'll let you know when it's taken". When it's done, a quiet notification says so (it appears in Notification Center without asking for permission first; you can turn it off in Settings → Notifications → justScope). "justScope status" also tells you the last request and how it ended.
- A **video, a stack or a Repeat run** asks first when the camera phone is too hot, its battery is very low or it's almost out of storage, just like the shutter button. Confirm to go ahead, or say "Cancel" and nothing starts.
- Siri and Shortcuts can't delete photos, change or delete your saved setups, or send anything anywhere.
- Every command is written to the camera phone's log as "asked by Siri/Shortcuts" (or "… on the remote"), so it can be told apart from a tap.

**Claude and other assistants on a Mac** (*build 5, test version*): a small Mac program, the justScope connector, lets Claude Code, Claude Desktop or the ChatGPT desktop app control the camera with the same actions and the same answers as Siri ("Zoom to 4 and focus on the centre", "take a stack when steady", "what's the camera doing?"), check that all is working from the camera phone's log ("is everything OK?", "why didn't the last photo save?"), and look at the photos to find problems ("why is this blurry?", "is my focus right?"). It never changes settings from what it sees unless you ask. For now it works only on a network you trust and must be started with `--test-network`, because the phones' new link isn't encrypted yet. Setup, safety and the config for each assistant: [`Design/Mac-Connector.md`](Design/Mac-Connector.md).

## Choosing where photos are saved

By default every photo and video is saved on the **camera phone**. With a remote connected you can choose to save them on the **remote** (iPhone or iPad) instead, or on **both**.

1. On either device, tap **⋯**, then **Save photos on: …**.
2. Choose **Camera phone**, **Remote** or **Both**.
3. With **Remote** or **Both**, choose whether to **Send RAW too** (about 10 MB more per photo) and **Send videos too** (tens of MB per minute). Photos, stacks and bursts are always sent (about 1–6 MB each). Anything not sent stays on the camera phone.
4. The remote needs permission to **add photos to its Photos library**. When you choose Remote or Both (or connect with it already chosen), the remote explains why; tap **Continue**, then **Allow**. Until it's allowed, photos wait on the camera phone and both screens say so. Tap **Allow…** there to be asked, or **Open Settings** if it was refused (Settings > justScope > Photos > Add Photos Only).

**Nothing is lost.** Each photo waits on the camera phone until the remote confirms that it arrived intact (checked against a fingerprint of the file) and is saved in its Photos. Only then, with **Remote**, does the camera phone delete its copy. If the connection drops, or the app is closed, the waiting photos are sent when the remote connects again. They go to whichever remote connects next.

**On screen:** a line under the top bar on both devices shows **"3 items waiting to send"** while photos are on their way, a problem in red if one failed (it is sent again by itself), and a warning **before** the camera phone's storage runs low while photos are waiting. Tap the line to open the setting.

The setting is kept when the app closes. It is **not** part of a saved configuration, so after you load a framing or configuration, both screens remind you where photos are saved now, with **Change** and **OK**.

## Digiscoping tips

- **Align the camera first.** Most dark rings and blurry edges come from the main lens being off-centre on the eyepiece. An adapter fixes this; zoom then removes what's left.
- **Focus the scope by eye first**, then fine-tune with the app.
- **Let things settle.** Use the timer or the remote, and wait a moment after touching the scope.
- **Use faster shutter speeds** (1/250 s or faster) for birds and wind. Raise ISO to keep the picture bright enough.
- **Heat shimmer** over warm ground or sea ruins sharpness at long range. Shoot early in the day. In bright light with a fast shutter, each photo freezes the shimmer, so the photos come out equally sharp but slightly bent in different places; **Stack** then lines them up and averages them, which also removes grain. **Burst** helps when some photos are blurred and others aren't (slower shutter, gusts).
- **A wavy, "fluid" live picture** on a firm mount in a breeze is usually a mix of tiny scope tremor and shimmer. With a fast shutter (1/250 s or faster) it doesn't blur the photos: the shake dot stays green. If it turns amber, use a faster shutter or **Steady**.
- **Lock colour** at the start of a session so a series of shots matches.
- **The screen stays on** while justScope is open, so carry a power bank on long sessions.

**Tropics, ocean and islands**
- **Haze** is strongest in the afternoon and over warm water. Mornings are clearest. Use **Haze: Low** (Colour → Picture) routinely and **High** for distant islands and ridges.
- **Bright sea and sand** fool the meter. Turn on **Exposure warnings** and lower **EV** until white birds and surf aren't marked red.
- **Salt spray and humidity:** wipe the scope's front lens and the phone lens often with a microfibre cloth. A film of salt looks exactly like haze and no software removes it.
- **Moving from air-conditioning into humid heat** fogs lenses for several minutes. Let the gear warm up before shooting.

**Night: Moon, planets and stars**
- Apps can't use the iPhone's Night mode, and the longest single exposure is about 1 second (the Shutter slider shows your phone's limit). Through a scope, the realistic targets are the **Moon, planets and bright stars**.
- Use **Manual** exposure: the Moon needs a **fast** shutter and low ISO (it's sunlit and easily blown out; check with Exposure warnings). Planets are tiny; use Zoom and the loupe.
- Turn on **Night mode** to keep your eyes adapted.

## Troubleshooting

| Problem | What to do |
|---|---|
| "Camera access is off" | Settings → justScope → turn on **Camera**. |
| Photos don't save | A red **"… not saved – reason"** warning shows on both phones. Most often: Settings → justScope → **Photos** → choose **Add Photos Only** or **Full Access**. Also check the storage warning. |
| Red **"Phone too hot"** warning, or the camera stops | The phone is overheating (sun, case, long video or Repeat run). Shade it, pause, let it cool; iOS can stop the camera at this level. |
| **"Camera paused"** warning | iOS took the camera: justScope went to the background, another app used the camera, or the phone is too hot. It clears by itself when the camera is back. |
| **"Video skipped n frames"** | The phone couldn't keep up (often heat). Turn off picture adjustments for video, or let the phone cool. |
| Remote stays on "Looking for a phone…" | Check that Wi-Fi and Bluetooth are on for both phones. Check that both phones run the **same version** of justScope. Check Settings → Privacy & Security → **Local Network** → justScope is on, on both phones. Then switch the remote to camera and back to remote. |
| Remote is connected but has no picture | Wait a few seconds. If nothing appears, switch the remote to camera and back. |
| **Manual exposure is n stops darker than the meter** (amber; or **Locked exposure …**) | A shutter and ISO set by hand (or a locked exposure) are more than 3 stops darker than what the camera's meter wants, for 2 seconds: typically a daylight setting used at dusk or at night. Tap **Auto** on the **Expo** tab for a bright picture. Tap **×** if you want it dark on purpose; it stays away until the exposure is close to the meter again. This and the "Picture very dark" note are one note: when the exposure is far below the meter, it says so; otherwise a setting that makes the picture very dark (such as a negative EV) is named. |
| **"Picture very dark – EV −3, exposure locked"** (or manual shutter and ISO) | A setting is making the picture dark. Set EV back towards 0, or tap **Auto** in Expo. With manual exposure, use a longer shutter or a higher ISO. A dark night scene with automatic settings is not flagged. |
| **"Long shutter (1/2 s) – live picture updates slowly"** | With a shutter of 1/4 s or longer, each live frame waits for the exposure, so the live picture smears and updates slowly. Photos are not affected. Use a shorter shutter (Expo) for a smooth live picture. |
| Picture is too soft | Use the loupe and adjust Focus by hand. Keep zoom at 3–4×: more only enlarges. Try a faster shutter (1/250 s or faster) and **Steady** or **Burst**. Then add a little **Detail** (Colour → Picture). |
| Picture is grainy | Use **Stack** (Shoot tab) on still subjects, or a lower ISO with a steadier setup. |
| Remote shows an error or won't connect after an update | Both phones must run the **same version**. Update both from TestFlight. |
| **"… runs a different version of justScope"** | The phones are connected but run different versions, so the remote can't read the camera phone. Update justScope on both. |
| Dark ring around the picture | Zoom in a little more, or re-centre the phone on the eyepiece. |
| Volume buttons don't take photos | They only work while justScope is open on the camera screen. |
| Something went wrong and you want us to look | Open the **⋯** menu and tap **Send diagnostics** (see [Sending diagnostics](#sending-diagnostics)). Add a line about what happened and roughly when. |
| "Untrusted Developer" when opening | Settings → General → VPN & Device Management → your developer account → **Trust**. |

## Sending diagnostics

justScope keeps a log of what it does on your device: app start and stop, connections between the phones, every photo and video and whether it was saved, setting changes and which phone made them, warnings, battery and temperature. When something goes wrong, the log lets us see what happened.

**To send it:**

1. Tap the **⋯** button at the top right (camera phone, remote iPhone or iPad).
2. Tap **Send diagnostics**. "Preparing diagnostics…" shows for a moment.
3. If Mail is set up, a new message to **justscope@searchingfool.com** opens with the file attached. Write what happened and roughly when, then tap **Send**.
4. Without Mail, the share sheet opens: choose AirDrop, Messages, Save to Files or another app. To send it to us by another mail app, use **justscope@searchingfool.com**.

To read it first, tap **View the log** in the same menu: it shows exactly the text that would be sent (the summary, then the log), and you can close it without sending.

On the **remote**, one tap sends the logs of **both** phones: the remote fetches the camera phone's log over the connection between them (they must be connected). If the camera phone runs an older version, the remote sends its own log and says so in the file.

**The log holds only what we need to find and fix a problem, nothing more.** The file is a zip named `justScope-diagnostics-…zip` with plain text you can read: the log (`app-log.jsonl`, and `app-log.1.jsonl` and `app-log.2.jsonl` when there are older parts; any logs kept around a problem in the folder `kept`), crash and performance reports from iOS (folder `MetricKit`), and `summary.txt`: app version, phone model (such as `iPhone13,2`), iOS version, whether this phone is the camera or the remote, battery, temperature, permissions, the current camera settings, and how many setups you have and how they are linked.

**What it does not contain:** no photos or videos, no location, nothing from other apps, no phone name, serial number or other ID of your phone. Names, notes and labels you type (framings, configurations, field values) are **never** included: they appear as `‹text 1›`, `‹text 2›`, …, numbered afresh each time the app starts.

**Privacy:** the log stays on your device. justScope has no internet code and never uploads it; it leaves your device only when you send it yourself. It takes at most about 4 MB: when it is full, the oldest part is removed.

## Roadmap

What each test build brings. Plans change as testing shows what matters most; the detailed plan is in [`Design/Development-Plan.md`](Design/Development-Plan.md).

### Build 3: in testing now

- **Settings remembered** when you close the app, restart the phone or update it, and checked against the camera itself.
- **Saved setups:** name your framings (scope, eyepiece, magnification, adapter, notes) and configurations (every camera setting), and load them from either phone or the iPad.
- **Hot phone protection:** the live picture switches to Original to cool down; your photos keep their adjustments.
- **Battery warning** from 30 %, with tips to make the battery last.
- **Warnings that don't cover your view:** on a phone they shrink to a small icon after a few seconds; tap to read them again.
- **Camera phone screen off** while you use the remote, to save battery.
- **Movable loupe:** drag the magnified area anywhere, double-tap for the centre, tap inside it to focus. Works on the camera phone, the remote and the iPad.
- **iPad remote** upright or sideways; **one remote at a time**, and a second remote is told why it can't connect.
- **Send diagnostics:** a log kept on your device that you can send to us by email or AirDrop when something goes wrong; from the remote it includes the camera phone's log. Nothing leaves your device unless you send it.
- **Fixes:** RAW photos while zoomed in no longer close the app (RAW is taken at 1×); no skipped frames at the start of a video; focus set by a tap or AF centre now stays put; the remote's sliders always show what the camera is doing.

### Build 4: in development

- **Focus peaking:** the sharpest edges outlined in red on the live picture (Focus tab, full screen, loupe), on each phone.
- **Faster connection in the field** without any Wi-Fi network, with "Connecting… attempt 2" shown while it tries.
- **Save photos on:** the camera phone, the remote (iPhone or iPad), or both. Each photo is checked after sending, and nothing is lost if the link drops. RAW and video can be switched on or off.
- **A shake meter that sees what the motion sensors can't:** movement measured from the picture itself, so **Steady** waits for truly calm moments; Burst keeps the frames with the least movement.
- **Your setup recorded in every photo:** framing, configuration, mode and what took the shot (shutter, remote, Steady, motion trigger), visible in Photos under Info. Can be switched off.
- **Better low-light performance**, and clear notes when settings make the live picture slow or very dark.
- **A Mac with an Apple chip as the remote** (built on `feat/macremote`: see [Using a Mac as the remote](#using-a-mac-as-the-remote)).

### Build 5: planned

- **Night and astro:** Moon and planets by "lucky imaging" (keep only the sharpest moments), a focus aid for stars, an arrow showing which way the object drifts out of view, then long stacks for stars and night scenes.
- **AI assistants:** control justScope with Siri and Shortcuts, and from Claude and other assistants on a Mac (a free plugin for Claude, submitted to Anthropic's directory once this build is on the App Store).

### Later

- Assistants on any device through an online connector (Claude, ChatGPT and others).
- An **Android** remote (phone or tablet) and a **Windows** remote for laptops; cheap older iPhones as remotes.
- **Live streaming** of what the scope sees.
- An Android camera app.

## Building and installing

Most people should use the [TestFlight public beta](#install-with-testflight) instead. This section is for building justScope from this source code with Xcode and installing it on your own phone.

**Requirements:** a Mac with Xcode 26 or later, and an Apple developer account. A free account works, but apps signed with it expire after 7 days; with a paid account they last a year.

1. Download or clone this repository.
2. Set up your signing details. These stay on your Mac and are never committed:
   - Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`.
   - In it, set `DEVELOPMENT_TEAM` to your Apple Team ID. Find it at developer.apple.com → Account → **Membership details**.
   - Set `PRODUCT_BUNDLE_IDENTIFIER` to something unique, such as `com.yourname.digiscope`.
   - Alternatively, skip this file and choose your team in Xcode under **Signing & Capabilities**. Xcode then saves the team into the project file, so don't commit that change if you share the code.
3. Double-click **`DigiScope.xcodeproj`** to open it in Xcode (the project keeps its original name, DigiScope).
4. On the iPhone, turn on **Developer Mode**: Settings → Privacy & Security → Developer Mode → On, then restart and confirm.
5. Connect the iPhone with a cable, unlock it, and tap **Trust** if it asks.
6. Choose the iPhone in Xcode's device menu at the top of the window, and press **Run** (▶).
7. Repeat for a second phone if you want the remote. **Both phones must run the same version.**

From the command line (replace `<UDID>` with the phone's id from `xcrun devicectl list devices`):

```
xcodebuild -project DigiScope.xcodeproj -scheme DigiScope -destination 'id=<UDID>' -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
```

The camera doesn't work in the iOS Simulator. There, the app shows its controls without a picture, which is only useful for checking the layout.

## How it works

For developers. The source is in `DigiScope/` (the app's original working name; the code, project and bundle ID keep it):

| File | Purpose |
|---|---|
| `CameraModel.swift` | Capture session on the physical 1x wide camera only (`builtInWideAngleCamera`, so iOS can't switch lenses or turn on auto macro). Handles focus, exposure, white balance, zoom, capture and saving, plus encoding the preview frames streamed to the remote and rendering the camera phone's adjusted (Enhanced) live view. |
| `CameraScreen.swift` | Camera phone UI: preview, adjusted-view overlay, Original/Enhanced chip, loupe, grid, badges, volume-button shutter (`onCameraCaptureEvent`). |
| `ControlPanel.swift` | The shared Focus / Exposure / Colour / Zoom / Shoot panel (Colour has White balance and Picture views), plus the Original/Enhanced chip. It only reads a `RemoteState` and sends `RemoteCommand`s, so the camera and remote screens use the same code. |
| `PictureFilter.swift` | Picture adjustments: haze (via `HazeFilter`), shadows/highlights (global, no halos), contrast around mid-grey in perceptual space, and detail (light noise reduction then luminance-only sharpening, radius scaled to image size). Core Image only, so it can be tested on a Mac. |
| `RemoteLink.swift` | Phone-to-phone link using MultipeerConnectivity: commands, state and JPEG preview frames. A message that can't be read (different app versions) is logged and shown on both phones. |
| `SetupRecord.swift` | The setup recorded in every photo and video (`Design/Setup-Metadata-In-Photos.md`): the fields, the caption, XMP in the declared namespace `https://github.com/lballaty/iphoneScope/ns/setup/1.0/` (prefix `digiscope`, registered before writing) with the caption written through IPTC Caption-Abstract and TIFF ImageDescription (XMP `dc:description`, which Photos shows), QuickTime `mdta` keys for videos, and `stamped(_:)`: ImageIO's lossless metadata rewrite, so the image is not re-encoded (Mac check: decoded pixels identical). ImageIO + AVFoundation only, so it can be tested on a Mac (`Tools/StabilizeMeasurements/SetupRecordCheck`). |
| `SetupRecording.swift` | Builds the record from the camera phone's state when an item is saved, and stamps it in one place, just before `PhotoLibrary.save` (Single and Burst in `finishAndSave`, Stack in `runStack`), so every save path carries the same bytes; videos and timelapses get it in their writers. What fired the shot is set at each entry point (`pendingTrigger`: shutter or remote, timer, Steady and its wait, motion trigger, Repeat shot n of N). A failure never blocks saving: the item is saved without the record, the reason is logged and shown. RAW (DNG) files are not stamped (ImageIO can't write DNG); the photo saved with them carries the record. |
| `Setups.swift` | Framings and configurations. A configuration is `SavedCameraSettings` plus picture, Repeat, Stabilize, Enhanced and night mode; a framing is a name, 5 field values and a configuration name. Both lists, the field labels and the selection are saved on the camera phone (`setupLibrary`) and reach the remote in `RemoteState.setups`; every action is a `RemoteCommand.setups(SetupAction)`, so both phones use one path. Loading goes through `applySavedSettings` (the same path as the start-up restore) and then reads the camera back (`checkLoadedConfiguration`); a mismatch is logged and shown. |
| `AssistantControl.swift`, `AssistantIntents.swift` | Siri, Shortcuts and Spotlight. `AssistantIntents.swift` holds the App Intents, their parameter types and the App Shortcuts (Siri phrases). Each intent only calls a handler in `AssistantControl.swift` (`AssistantActions`), which checks the camera's state, sends ordinary `RemoteCommand`s through `AssistantBridge` (on the camera phone to `CameraModel.handle`, on a remote over the link with the source "Siri/Shortcuts on the remote"), waits until the camera's state shows the change and answers with what changed. Every intent opens the app and needs the phone unlocked; this is declared in each intent's own body, because Xcode's metadata extraction doesn't see protocol defaults (`Tools/DeviceTests/check-intents-metadata.py` checks the built app). **Cold start:** a request in the first 30 s of the process (kernel start time) or before any screen has shown waits 15 s for the camera (25 s on a remote) instead of 8, and logs `assistant: camera ready after N s (cold start; app started M s before the request…)`. **Long photos:** after `answerWithin` (5 s) Take Photo answers "started"; `AssistantFollowUp` watches on, logs `… follow-up after N s: …`, posts a provisional (no prompt) notification and keeps the outcome for the status answer. |
| `ShotRecords.swift`, `ShotInfo.swift` | The camera phone's last 5 photos for an assistant's picture tools, in memory only: each one's settings as it was taken, motion, burst/stack frame scores and thumbnails, and its review. The newest one's record goes in the state (`lastShot`); a remote asks for one with message kind 7 (reply kind 8). `ShotInfo.swift` holds the wire types and is also compiled into the Mac connector. |
| `AssistantBridge.swift` | The phone side of the assistant handlers: `AssistantBridge` (this phone's `CameraModel`, or the camera phone through this remote's link; cold-start wait, commands marked "Siri/Shortcuts"), the quiet notification for long requests, and `AssistantPlatform`. `AssistantControl.swift` itself is UIKit-free and is also compiled into the Mac connector. |
| `Tools/MacConnector/` | The Mac connector (`justscope-connector`, an MCP server on stdio): the app's `NWLink.swift`, `AssistantControl.swift`, `AssistantText.swift` and `RepeatRun.swift` compiled unchanged, plus Codable mirrors of the link messages (`WireMirror.swift`, checked by `check-wire-contract.py`), the link target, the tools and the MCP server. `build.sh`, `test.sh`; see `Design/Mac-Connector.md`. |
| `AssistantText.swift` | The requests' log lines and the spoken-name matching, free of UIKit. Typed names are always in curly quotes, so Siri says them and the always-on log hides them (`‹text N›`); tested on the Mac by `Tools/LogTests/run.sh` with `DiagnosticsText.swift`. |
| `AssistantSweep.swift` | Diagnostics-only device tests of those handlers: the sweep (`-diagAssistantSweep YES`, plus `-diagAssistantSweepPreflight YES` with the camera phone on `-diagFakeThermal critical`) runs each handler as Siri would, including a long Stack photo and its follow-up, and checks the camera's own readback; `-diagAssistantColdStart YES` sends a request the moment the app starts. Run with `Tools/DeviceTests/run-all.sh --only assistant`. |
| `SetupsView.swift` | The Setups button and sheet (lists, framing editor, field names), shared by the camera phone and the remote. |
| `SetupsDeviceTest.swift` | Diagnostics-only device test: `-diagSetupsTest run` (save/load/rename/delete/framing, each load read back from the camera), `check` (lists after relaunch or update), `remote` (the same from the remote), `sample` (sample lists for layout checks); `-diagOpenSetups YES` opens the sheet at launch. Run `-diagSettingsTest backup` first and `restore` after: the backup includes the lists. |
| `FastShooting.swift`, `FastShootTest.swift` | Build 4 fast shooting: burst size and keep, Fast shutter, the slowest auto shutter (the camera's `activeMaxExposureDuration`, reapplied at every start and read back into the log), the ready-made Action configuration (added once). Device test `-diagFastShootTest sweep|count` (`Tools/DeviceTests/fastshoot.sh`; `count` adds 6 photos). |
| `Loupe.swift`, `LoupeScriptTest.swift` | The movable loupe shared by both phones: area, crop and tap maths, the mini-map, the touch surface (drag, double-tap, tap), throttled logging and the self-test; the scripted device test. |
| `ControlsTest.swift`, `UITestSupport.swift`, `DigiScopeUITests/` | Device tests of every control. The in-app sweep (`-diagRemoteControlsTest` / `-diagCameraControlsTest`) calls the closures the on-screen controls hold, through `ControlProbe`. The XCUITest target drives the real UI with real touches through a hidden bridge (`-diagUITest`). Both check the camera's own readback, what each screen shows and the step IDs in both logs. Run them with `Tools/DeviceTests/run-all.sh` (see `Tools/DeviceTests/README.md`). |
| `RemoteScreen.swift`, `RemotePreview.swift` | Remote phone UI: live picture, tap-to-focus, loupe, grid. On iPad the controls keep a readable width (`padReadableWidth`). A diagnostics-only launch switch (`-diagCapture YES -diagFakeRemote YES`) shows a sample camera state and picture, for checking the remote layout without a camera phone. |
| `ContentView.swift` | Chooses Camera or Remote mode on iPhone; an iPad is always the remote (`DeviceKind.isPad`) and never creates the camera. Logs the device, role and screen size at launch (diagnostics). |
| `CameraPreview.swift` | Camera preview layer with tap handling, and the adjusted live view drawn over it. |
| `PhotoCapture.swift` | Capture delegate (processed photo + optional RAW, its kind) and saving to Photos (RAW attached as the alternate); one `[PHOTO_SAVED]` line per item (format, pixel size, bytes, RAW kind). |
| `RawAndResolution.swift` | RAW and high-resolution rules (J15, `Design/RAW-And-High-Resolution.md`): RAW kind (Bayer / ProRAW), the plan per mode and zoom, the 1 GB storage guard, Standard / Full photo sizes, the `[RAW_PLAN]` / `[PHOTO_SAVED]` / `[PHOTO_RESOLUTION]` lines. Checked by `Tools/RawCapture/RawRulesCheck`; ported to Android as `RawAndResolution.kt`. |
| `StackTIFF.swift` | Stack's 16-bit TIFF (LZW, camera EXIF kept) from the combined floating-point picture. Checked by `Tools/RawCapture/StackTIFFCheck`. |
| `PhotoTools.swift` | Burst/stack sharpness score (average edge strength over the central half), one encoder for adjusted and stacked photos that keeps the original's file type and metadata, review images for the remote. Core Image only, so it can be tested on a Mac. |
| `PhotoStacker.swift` | Stack mode: drops the blurriest frames, aligns the rest to the sharpest with Vision translational registration (coarse on a 1024 px copy, then fine on a full-resolution centre crop; measured error under 0.4 px), leaves out frames shifted more than 5% of the width, and averages in Core Image. Core Image + Vision only, so it can be tested on a Mac. |
| `MotionMonitor.swift` | One continuous Core Motion feed (30 Hz) while the camera runs: shake level (still / settling / shaking), shoot-when-steady, and the peak rotation during each capture. |
| `FrameBurst.swift` | Fast shooting from the live frames (build 4): **pre-capture** (0.5–2 s; the camera phone keeps the last moments of the live picture in memory, 10 frames a second, and a press or the motion trigger saves them with the shot as upright HEIC photos at the live frames' resolution, 1128 × 1504 on an iPhone 12) and the **high-speed burst** (Burst takes its frames from the live stream, about 30 a second, ranked and kept like Burst). Frames are copied into the app's own buffers (at most 80 held; beyond that a frame is refused and logged), and a 10 s "frames kept" line logs copies, time per copy and memory. Settings: `preCaptureSeconds` and `highSpeedBurst` (a launch argument with that name applies for one launch, unsaved); their controls arrive with fast shooting's settings (`feat/fastshoot`). Tests: `Tools/StabilizeMeasurements/FrameBurstCheck/` (Mac), `Tools/DeviceTests/fastframes.sh` (device, heat and battery). |
| `ImageMotionMeter.swift` | Movement measured from the picture: `TileCorrelator` (phase correlation of 64 px tiles, sub-pixel), `ImageMotionMeter` (whole-picture shift and shimmer between two live frames) `PictureSteadiness` (10 checks a second, 5 while the phone is hot; picture speed in photo pixels per second, level from the blur at the current shutter speed, bump detection) and `PictureDrift` (the picture's steady drift over the last 5 s in the upright picture, photo px/s, and the time until the centre reaches the edge: the reading for the drift arrow, `CameraModel.pictureDrift.reading()`). Used with the sensors for the shake dot, Steady and Burst/Stack ranking. Accelerate + Core Image only, so it can be tested on a Mac: `Tools/StabilizeMeasurements/ImageMotionMeterCheck/` (accuracy, same answers as before the build 4 speed-up, no false movement, cost, drift). |
| `FocusPeaking.swift` | Focus peaking: the sharpest edges of a grey picture (camera phone: the live frame's brightness read straight from the camera, whole picture at half size or the loupe's area at full detail; remote: its received frames), marked red where the edge strength is near the picture's sharpest and well above its noise. Accelerate only, tested on a Mac (`Tools/StabilizeMeasurements/FocusPeakingCheck`). |
| `PeakingOverlay.swift` | Shows the peaking marks over the live picture: on the camera phone inside the loupe's magnification, on the remote over the received picture (worked out on the remote). |
| `VideoRecorder.swift` | Video mode: AVAssetWriter fed from the live frames (so the remote picture keeps working), HEVC or H.264, frames scaled to at most 1920 px, picture adjustments per frame (switched off for the rest of a recording if they are too slow for 15 frames in a row, rather than dropping frames). The writer is made when recording starts, and up to 6 frames may wait for the encoder, so a single slow frame doesn't cause skips; skipped frames are logged with their frame number and time, with the slowest frame and the deepest queue. AVFoundation + Core Image only, so it can be tested on a Mac. |
| `RepeatRun.swift` | Repeat settings (interval, count/time limits, battery stop, timelapse rate) with clamping and the summary/clock text. The run itself is in `CameraModel` (a main-actor loop: limits checked before each shot and once a second while waiting; each saved photo kept as a temporary file for the timelapse). |
| `TimelapseWriter.swift` | Joins a run's photos into an HEVC (or H.264) .mov: each photo decoded upright straight at ≤ 1920 px (ImageIO thumbnail decode, one at a time), fitted onto a fixed canvas, one frame each. AVFoundation + Core Image only, so it can be tested on a Mac. |
| `SceneMotionDetector.swift` | Motion trigger: the centre 70% of each frame reduced to a 48×64 grey grid, normalised by its mean brightness, lined up with a slowly updated background (whole-picture shift found by search; 2 cells or more = phone/scope moved, start afresh), a sudden 3% change in overall brightness = light changed, start afresh; a cell changes when it differs from the background cell and its neighbours, and only cells in a solid patch count; changed cells keep their background (up to 5 s) so a new object doesn't fade. Fires when that fraction is over the sensitivity on 2 checks in a row (about 5 a second). Tested on the operator's scope photo: bumps up to 40 px, ±6 px wobble and a ±1.5 EV ramp never fire; a 150×120 px object fires at Med and High, an 80×60 px one at High. Core Image only. |
| `CaptureDiagnostics.swift` | Log calls: `mark(_:)` writes every line to the always-on log (`level`, `capture`, file and line are optional parameters); `beginCapture`/`endCapture` give each photo, burst, stack, video and timelapse a capture ID. Test mode (launch argument `-diagCapture YES`) adds the camera's bytes, the bytes saved, metadata summaries and timing marks (`log.jsonl`) in the app's Documents folder, and the high-rate lines (armed and detect ticks, loupe moves, the 10 s load line). |
| `DiagnosticsLog.swift` | The always-on log (see below), the previous-session check, permission, battery and thermal change logging, and the MetricKit subscriber. |
| `ExposureProbe.swift` | The exposure warning (manual or locked exposure more than 3 stops below the camera's meter for 2 s, from `exposureTargetOffset`, checked once a second, clears above −2 stops) and low-light diagnostics: the active format's limits at start, an exposure line every 10 s (mode, shutter, ISO, offset from the meter, auto-exposure ceiling, frame durations, low-light boost, live brightness), the processing each capture asks for, and `-diagExposureProbe YES` (one change at a time, one photo each). Findings: `Design/Low-Light-Investigation.md`. |
| `PictureChecks.swift`, `CameraPictureChecks.swift` | Live-picture checks on the camera phone: very dark picture (brightness from a 16 × 12 sample grid twice a second; below 6 % for 2 s, clear above 10 % for 1 s; note only when a setting explains it), live frame rate (below 5 fps for 2 s), long shutter (1/4 s or longer), and the lens moving while focus is locked without the app asking (warning line with old and new position). Decisions free of UIKit, tested on the Mac; notes go through `DeviceWarningMonitor` to both phones. |
| `DiagnosticsText.swift` | The log's text rules (typed text → `‹text N›`) and self-checks; free of UIKit, tested on the Mac by `Tools/LogTests/run.sh`. |
| `DiagnosticsSend.swift` | **View the log** (QuickLook of the text that would be sent) and **Send diagnostics**: packs the log, the MetricKit reports and `summary.txt` into a zip (on the remote with the camera phone's zip, fetched over the link) and opens Mail or the share sheet. The support address is one constant, `DiagnosticsSupport.supportAddress` (`justscope@searchingfool.com`). |
| `HazeFilter.swift` | Haze reduction: per-colour black-level (veil) removal, wide gentle local contrast, a little vibrance. Tuned on a real hazy landscape to avoid halos around bright water. |
| `ExposureAnalysis.swift` | Histogram and blown-highlight mask from a 240 px copy of the live picture. |
| `Overlays.swift`, `ReviewView.swift` | Histogram/warning overlays, the phone-warning strip, red night mode, last-photo review on the remote. |
| `DeviceWarnings.swift` | On-screen phone warnings: `DeviceWarningMonitor` on the camera phone watches thermal state, battery, free storage, save failures, camera interruptions, skipped video frames and an exposure far below the meter; the list is mirrored to the remote in `RemoteState`, and red heat/battery/storage warnings make video, Stack and Repeat ask before starting. Every change is logged. Test switches: `-diagFakeThermal`, `-diagFakeBattery`, `-diagFakeStorageMB`, `-diagFakeSaveFailure`. |

Shoot-when-steady and the shake dot use Core Motion: the phone counts as still when rotation is under 0.02 rad/s and acceleration under 0.015 g (for 0.6 s for Steady); settling is under 0.08 rad/s. A photo is reported as moved when the peak rotation during the capture exceeds 0.04 rad/s. These thresholds are a first guess and may need tuning in the field.

They also use the movement of the picture itself (`ImageMotionMeter.swift`), because the sensors miss small tremor: on a firm railing in a breeze (2026-12-11) they read 0.002–0.007 rad/s while the picture moved a median 14 photo pixels per second. 10 times a second, a 256 px grey square is taken from the centre of the live frame's brightness (read straight from the camera's frame with Accelerate, at the frame's own resolution; through Core Image this cost 6.9 ms a check on an iPhone 12), cut into 16 tiles, and each tile is lined up with the same tile of the previous check by phase correlation (Accelerate FFT, two tiles per transform, Gaussian-weighted, sub-pixel peak; known shifts are read within about 0.05 px). While the phone is hot it checks 5 times a second instead of 10. The 10-second load line has the checks' wall-clock time and their own CPU time; above 2% of a core the log gets a "log self-check: picture steadiness …" warning (once per launch). The median tile shift is the whole picture moving; how far the tiles disagree with it is shimmer (logged, not shown). The picture's level is the blur a photo would get at the current shutter speed: **still** under half a photo pixel, **settling** under 1.5 px, **shaking** above, or when the picture moves more than 600 photo px/s (40 px in one check), or when it had detail and suddenly no tile matches (a bump). Only tiles that agree with the whole-picture shift (within 2 px) count, so a featureless or out-of-focus picture, whose tiles scatter at random, reads as not measurable instead of as movement. A level needs two checks in a row, and the first second after the camera starts or the zoom changes is ignored (the camera is still settling). On the iPhone 12 on the scope, the live (unstabilised) picture moved 40–200 photo px/s in a breeze; with tighter first guesses the dot changed 148 times in 7 minutes. The dot shows the worse of the sensors and the picture; Steady waits for both, or for the sensors alone when fewer than 4 tiles have enough detail. A change of the dot is logged with the signal that decided it once the new level has held 1 s (with the brief changes before it counted, and a `shake 10 s` line of changes and time per level for every 10 s in which it changed); a `picture 10 s` line summarises the picture checks in the always-on log (minimum, median, 90th percentile and largest speed, jumps, shimmer, detail, time, CPU time, and the drift over the last 5 s), and the test-mode log keeps the once-a-second `picture second` line and every jump (in wind these lines were three quarters of the always-on log, 29 Dec); each capture logs the picture speed, and the 10-second load line includes the picture check's time. Burst and Stack rank each frame by its sharpness, halved if the sensors' peak rotation during the capture exceeded 0.04 rad/s or the picture's peak speed during the capture (or the latest check, if none fell inside it) times the shutter time is half a photo pixel or more; the log has one line per frame with both signals, the score, the rank and whether it was kept.

Measured on the same test material (1x, 1/332 s, ISO 32), which settled two other ideas. **Picking the sharpest of many frames** gains nothing at fast shutter speeds: the 12 frames of a stack differed in sharpness by 0.6%, while the sharpness measure flags a frame blurred by only 0.4 px at 75 times that spread, so the frames really were equally sharp. **Aligning patch by patch before averaging** ("lucky imaging", for shimmer) was prototyped and not adopted: after Stack's whole-frame alignment the patches were only 0.12 px from the frames' average shape, and patch alignment kept no more detail (mid-scale detail +1%, finest −16%) at about four times the time. Stack itself kept all of a single frame's detail with about a third of its grain.

The live picture is sent as portrait JPEGs, 540 px wide, at up to 12 frames per second. Only one frame is in flight at a time: the camera waits for the remote to acknowledge each frame, so the picture never lags behind on a slow link. In loupe mode the camera sends a quarter of the frame each way (one sixteenth of its area) around the remote's chosen point, at the live frames' own resolution: one camera pixel per picture pixel, not scaled down. The live frames are smaller than the sensor (1128×1504 on an iPhone 12, so a 282×376 crop; measured 2026-12-11), so the loupe shows more detail than the normal picture but less than the saved photo (use **Centre 100%** on the last photo for that).

**Movable loupe.** The area is its centre in portrait picture coordinates (0–1, origin top-left), clamped to 1/8–7/8 so the crop stays inside the frame (`LoupeArea` in `Loupe.swift`). The remote sends `setPreviewLoupeArea(on:x:y:)` for on/off, the end of a drag and a double-tap, and `moveLoupe(x:y:)` during a drag (sent like a slider: the latest value, at most 15 a second). A tap at point p of the loupe (0–1) focuses at `area + (p − 0.5) / 4`. The camera phone's own loupe scales its preview 4× about an anchor chosen so the area sits in the middle of the screen, and maps a tap back through the same scale and the 3:4 picture's place on screen. Compatibility: the camera phone's state carries `loupeAreaSupported`; a remote sends the area only when it is there, and otherwise the old `setPreviewLoupe(Bool)` (centre only) with a note on screen. A camera phone treats `setPreviewLoupe` from an older remote as the centre. The log records loupe on/off, moves (at most twice a second), where each drag ended, each focus tap with its mapped point, and the camera's crop in pixels. Tests: `-diagCapture YES -diagLoupeTest YES` checks the maths at launch; `-diagLoupeScript camera|remote|remote-hold` drives the gestures' functions on a device and checks where the area and focus land (`LoupeScriptTest.swift`); `-diagLoupeOldCamera YES` makes a remote treat the camera phone as an older build.

**Device tests and touch logging.** `Tools/DeviceTests/run-all.sh` runs the whole device suite on a wired camera phone and remote. It takes the found state, then runs the capture regression, settings persistence, the all-controls test both ways, the loupe and the user-simulation UI tests. Then it restores both devices, diffs their settings against the found state, checks for new crash reports and prints a PASS/FAIL summary. Details are in `Tools/DeviceTests/README.md`. With diagnostics on, every touch that acts is logged on the phone where it happened: button presses, picker and switch changes, the start and end of slider drags, and taps on the picture, loupe and preview, with their position and what they did. Taps outside the visible picture are logged as ignored. The camera phone logs every command it carries out with its source ("asked by remote" or "camera phone"). Focus and exposure changes land at the next frame, which at a 1 s exposure is 1–2 s after the command.

**Always-on log.** `Documents/Diagnostics/app-log.jsonl`, one JSON object per line, in every build and launch. Each line has `t` (UTC, milliseconds), `lvl` (`info`, `warning`, `error`), `ev` (the event), `src` (file and line that logged it), `cap` (capture ID such as `burst-3`, while a capture runs and on its save lines, including saves that finish after the shutter is free), `app` (version and build), `dev` (model identifier), `ios`, `role` (`camera`, `remote`, `iPad remote`), `sess` (8-character ID per launch) and `seq` (line number in the session). Lines are written on a background queue; at 3 MB the file becomes `app-log.1.jsonl` and that one `app-log.2.jsonl` (the oldest is removed), so three files of 3 MB are kept: about 5 hours of a windy field session (`Tools/LogTests/replay-log-rules.py`; two files of 2 MB held 43 minutes on 29 Dec), and a `log: filling fast` warning says when a part filled in under 80 minutes. **Kept problem logs:** when something goes outside its expected range (one table, `LogAnomaly.swift`: error lines, a crash found at the next launch, failed or very slow saves, heat, a camera interruption, failed self-checks, Send diagnostics or Send feedback started, the remote's slow live picture while a picture aid is on, link drops, the battery falling 10 % within 15 minutes, the focus aid far from its best, the lens not following the slider, picture detail collapsing with focus unchanged), the previous and live parts are copied into `Diagnostics/kept/<time>-<reason>/` and the next 10 minutes follow (`KeptLogs.swift`); anomalies in that window join it. Kept logs are never overwritten; they go with Send diagnostics, and are deleted only when the user says Delete (asked after a send, or from the ⋯ menu's "Problem logs kept (N) – send or delete" row). At 30 MB of kept logs no new one is made and nothing is deleted. Off in test mode unless `-diagKeepLogs YES`. More than 60 info lines in a second are dropped and counted (a warning line says how many); write failures go to `os_log` and are counted in the summary.

Always logged: app start (launch number, version, device), foreground and background; permissions (camera, Photos add-only) at start, on return to the screen and on every request; battery level and charging, low power mode, thermal state, memory warnings; every command the camera phone carries out, with its source (`asked by camera phone`, `asked by remote`; a slider drag gives at most two lines a second, four in test mode, and always the last value); on-screen messages and camera status with the code path; warnings shown and cleared; each capture's start and end, `save queued` and `save done`, and each save result with the exact error; link events (found, inviting, connecting, connected, dropped or failed with the likely reason, advertising or browsing failures, unreadable messages); settings restored and saved; setups actions. Text the user typed never reaches the log or the summary: curly-quoted names, `CaptureDiagnostics.userText` and straight-quoted text in `setups:` lines become `‹text N›`, numbered in the order first seen in this launch (in memory only; no hash, no length), and the summary uses the same numbers (`DiagnosticsText.swift`). The link's per-install ID is not logged; the per-launch `sess` is the only identifier. **Self-checks:** a save line without a capture ID, or a `setups:` line with straight-quoted text, adds an error line `log self-check: …` naming the code path. **Tests:** `Tools/LogTests/run.sh` (Mac, no device) checks these text rules and both self-checks; `Tools/DeviceTests/logging.sh` checks both phones' logs, packages and View the log on devices, and fails on any self-check line, typed name or device name.

**Previous session.** The app records its state (`starting`, `on screen`, `in the background`, `terminating`) in `UserDefaults`. At the next start, a session that ended while on screen or starting is logged as a warning naming that session and its last line (a crash, a freeze, running out of memory, or a stop by Xcode); one that ended in the background is logged as normal. **MetricKit:** diagnostic reports (crashes, hangs, CPU and disk-write exceptions) and daily metrics are kept in `Documents/Diagnostics/MetricKit/` (newest 30), with one log line each.

**Live-picture checks.** Always-on lines: `picture very dark: N % mean brightness for 2 s; likely cause: EV −3.0, exposure locked; shutter …` (or "no setting explains it … the scene is dark"), `picture brightness back to normal`, `live picture slow: 1.0 fps for 2 s (below 5); shutter 1/2 s, thermal normal: long shutter …`, `long shutter 1/2 s: live picture updates slowly (note shown)`, `focus: lens moved while locked, 1.000 -> 0.800, not asked by the app in the last 1.5 s` (warning). The test-mode load line ends with `live picture N fps`. Tests: `Tools/LogTests/run.sh` (Mac) and `Tools/DeviceTests/picture-checks.sh` (devices; switches `-diagPictureCheck dark|long`, `-diagNudgeLens YES`).

**Diagnostics from the remote.** Send diagnostics sends message kind 4 (`diagnosticsRequest`, with a request ID) to the camera phone, which answers with `MCSession.sendResource` of its own zip; the remote waits up to 30 s. Only a camera phone whose state has `diagnosticsSupported` is asked. Test switches (with `-diagCapture YES`): `-diagLogCapBytes N` rotates at N bytes; `-diagSendDiagnostics YES` and `-diagViewLog YES` open Send diagnostics or View the log 4 s after the screen appears; `-diagLogForgetState YES` removes the log's two preference keys (`diagLog.session`, `diagLog.launches`) for a device hand-back.
