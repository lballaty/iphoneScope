# Research: which camera-app features and controls users actually value

**File:** Design/Research-User-Valued-Features.md
**Description:** Follow-up to Design/Research-Camera-App-Features.md. That document listed what camera apps and phones *offer*; this one collects evidence of what *users* value and complain about: app-store reviews, digiscoping and astro forums, published research on how people hold and touch phones, and polls on manual controls, RAW and presets. Ends with an updated ranking for justScope and a list of things to measure with our own tester. Research only; nothing is built or scheduled.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, research sub-agent)

How to read this: sections 1 to 5 are **facts**, each with a link. Section 6 onwards is **judgment**, marked as such. Evidence strength is rated:

- **Strong**: several independent sources agree, at least one with numbers from many people.
- **Moderate**: a few independent sources agree, or one good study.
- **Weak**: one source, a vendor claim, an anecdote, or an inference.

**Biggest limit of this research (fact):** the research tools could not read Reddit at all (the site blocks them), so r/digiscoping, r/birding, r/birdphotography and r/astrophotography are **not covered**. Forum evidence comes from BirdForum, Rokslide (a hunting forum with a lot of digiscoping) and Cloudy Nights instead. Most app-store evidence is a sample of the reviews each store shows, not a full count. No survey of digiscopers was found anywhere.

---

## 0. Summary (judgment)

**What the evidence says, in short:**

1. **Speed is the most repeated complaint about "pro" camera apps**: slow start, slow lens switch, delay between shots. Users go back to the phone's own camera for quick moments. (Strong)
2. **Most people prefer ready-made presets to manual dials**; manual controls are used "sometimes", mainly because they take time to set up. (Moderate; self-selected polls)
3. **Digiscopers need three things from an app**: stay on one lens, release the shutter without shaking the phone, and focus by hand. justScope already does all three. (Moderate; forums, mostly older threads)
4. **Bird photographers rate "capture before you press" very highly** on dedicated cameras. Video pre-roll is the phone version of this. (Moderate)
5. **Hidden gestures and buried menus hurt**: people do not discover what they cannot see. (Strong)
6. **Physical buttons are valued when they behave like a camera's shutter** (volume buttons, Bluetooth clickers, grips, Sony's half-press button). Apple's Camera Control, by contrast, drew mostly negative user reviews, and Apple turned its light-press adjustments off by default in iOS 26. (Moderate)
7. **People hold phones in many ways and switch grip often**; the screen centre is the most accurate area to touch, corners the least. (Strong)

**Updated top 5 for justScope (judgment, section 8):**

| # | Recommendation | Change from the earlier top 10 |
|---|---|---|
| 1 | **Video pre-roll** (save the seconds before the press) | Was #3; moves up |
| 2 | **Speed: fast start, no shutter delay, fast switching**, measured and shown in diagnostics | **New**; not in the earlier list |
| 3 | **Ready-made presets** (scene presets carried by the Mount type in framings) | Presets were #8, Mount type #1; merged and kept high |
| 4 | **Shutter without touching the screen**: volume up assignable, clicker, hold-to-focus | Was #5; kept, but **Camera Control dials dropped down** |
| 5 | **Visible, reachable controls**: no hidden gestures, main controls near the bottom middle, landscape grip | Was #7; moves up |

Level indicator, bracketing and aspect ratio stay worth doing because they are cheap, but **no user evidence was found that people ask for them**; they move below the top 5.

---

## 1. App-store reviews of leading camera apps (facts)

| App | Rating (store, as fetched) | What users praise | What users complain about |
|---|---|---|---|
| **Halide Mark III** (iPhone) | 4.4 from about 14,000 ratings ([App Store reviews](https://apps.apple.com/us/app/halide-mark-iii-pro-camera/id885697368?see-all=reviews&platform=iphone)) | RAW quality ("stellar"), manual ISO, shutter and focus, film-like look; "quick 10 min learning" | "a noticeable 1s delay on open and switching between each camera"; the built-in camera is faster for quick shots; crashes needing reinstall; photos not saving (developer confirmed a fix in progress) ([same page](https://apps.apple.com/us/app/halide-mark-iii-pro-camera/id885697368?see-all=reviews&platform=iphone)). Older reviews: manual controls "a bit confusing", wished for shutter priority, "intimidating… a confusion of quick and gesture changes, no accompanying support doc"; ProRAW delay between shots matters for street photography ([JustUseApp review collection](https://justuseapp.com/en/app/885697368/halide-mark-ii-pro-camera/reviews); [Macworld comparison](https://www.macworld.com/article/3264217/halide-mark-iii-vs-apples-new-iphone-18-pro-camera-app.html)). One 2026 review estimates about 2 s to a shot with the stock app versus 10–15 s with Halide ([apps400](https://apps400.com/iphone-apps/halide-camera-iphone-review-2026), secondary). |
| **ProCamera** (iPhone) | 4.7 from about 12,000 ratings ([App Store reviews](https://apps.apple.com/us/app/procamera-raw-manual-camera/id694647259?see-all=reviews&platform=iphone)) | "No other app provides as many manual controls"; trusted for RAW; one-tap perspective correction; long-term loyalty | Move to subscription; an update changed JPEG to HEIF unasked; "a lot of options" means a learning curve |
| **Blackmagic Camera** (iPhone) | 4.8 from about 26,000 ratings (US), 4.7 from 3,313 (UK), Apple Editors' Choice ([App Store US](https://apps.apple.com/us/app/blackmagic-camera/id6449580241); [UK reviews](https://apps.apple.com/gb/app/blackmagic-camera/id6449580241?see-all=reviews&platform=iphone)) | Free, pro manual controls, replaced the paid FiLMiC Pro for many | Device-specific bugs (stabilization on a newer iPhone), battery drain and heat in long recordings, storage; "the interface can overwhelm new users", changing LUTs means leaving to settings; audio out of sync; app closed itself after 3–4 hours of timelapse; breaks with Display Zoom on an iPhone SE ([JustUseApp](https://justuseapp.com/en/app/6449580241/blackmagic-camera/reviews); [unstar.app summary of 31 recent 1–3 star UK reviews](https://unstar.app/app/6449580241/is-it-legit?country=gb&platform=ios), secondary) |
| **Open Camera** (Android) | About 4.0 from about 280,000 reviews ([Google Play](https://play.google.com/store/apps/details?id=net.sourceforge.opencamera)) | Free, full control, configurable volume keys and layout | "Startup is pretty slow, so quick pics aren't possible"; shutter lag after an update; "impossibly hard to find how to enter pro mode… (2 days of research)"; left/right-handed layout confused when the phone is upside down on a gimbal; interface "looks primitive" ([Google Play](https://play.google.com/store/apps/details?id=net.sourceforge.opencamera); [Android Authority](https://www.androidauthority.com/samsung-default-app-open-camera-comparison-3726024/); [SourceForge reviews](https://sourceforge.net/projects/opencamera/reviews/)) |
| **NightCap** (iPhone, astro) | About 4.4 from about 2,600 ratings (aggregator) ([AppGrooves](https://appgrooves.com/ios/754105884/nightcap-camera/realtime-dreams-limited); [App Store reviews](https://apps.apple.com/us/app/nightcap-camera/id754105884?see-all=reviews&platform=iphone)) | Stars, star trails, Milky Way, northern lights; manual ISO and long exposure; averaging frames to cut noise | **Moon photos** are the most common disappointment (the developer itself does not recommend it for the Moon "unless you have a telescope handy"); blurry stars; freezes when settings change a lot; "slow to react"; unclear instructions; no timer to end star trails; one user could not focus on stars after upgrading phones |

Moment Pro Camera, MotionCam and Lightroom's camera were not sampled (the Moment review page did not load; the others were not reached in time).

**Patterns across apps (fact, counted over the five rows above):**

- **Speed / lag / slow start** is a complaint for **4 of 5** apps (Halide, Open Camera, NightCap, Blackmagic "sluggish").
- **Hard to learn / controls hidden or overwhelming** for **4 of 5** (Halide, ProCamera, Blackmagic, Open Camera).
- **Crashes, lost photos, updates changing settings** for **4 of 5** (Halide, ProCamera, Blackmagic, NightCap).
- **Manual control and RAW** are the leading praise for **all 5**.
- No sampled review complained about one-handed reach; "one-handed" appears only in Halide's and Apple's own marketing text.

Why third-party apps are slower (fact, from a developer): Apple's "zero shutter lag" picks the frame from the moment you tapped, but it **does not work with manual shutter speed and ISO**, which is exactly how pro apps are used; without it, capture takes the *next* frame, about 1/5 s later ([Lux: Halide for iOS 17](https://www.lux.camera/halide-for-ios-17/)).

---

## 2. Digiscopers, birders and astro users (facts)

**What digiscopers ask an app to do** (BirdForum, Rokslide; most threads 2–7 years old):

- **Stay on one lens.** The single most common question. Zooming past about 3× makes the iPhone switch lens and the screen goes black behind the adapter ("Camera lens is switching when you zoom. Use an app that locks the camera lens.") ([Rokslide: phone going blank](https://rokslide.com/forums/threads/phone-going-blank-while-digiscoping.417259/); [Rokslide: Magview vs Ollin](https://rokslide.com/forums/threads/digiscoping-magview-vs-ollin.276875/page-3); [BirdForum: iPhone 16 Pro](https://www.birdforum.net/threads/iphone-16pro.467161/)). Apps recommended for this: Moment Pro Camera, ProCamera, Beastcam, Blackmagic (video), PhoneSkope, adapter makers' own apps (Magview, Mountain Mag, Kapture) ([Rokslide: lock telephoto](https://rokslide.com/forums/threads/app-to-lock-telephoto-lens-for-iphone-11-pro-max-digiscoping.165728/); [BirdForum: 13 Pro Max](https://www.birdforum.net/threads/which-app-to-control-and-work-with-iphone-13-pro-max-camera.439119/); [Epoch Outdoors](https://epochoutdoors.com/blogs/mountain-mag/how-to-digiscope-with-an-iphone); [Kapture Camera](https://apps.apple.com/sr/app/kapture-camera/id6754580064)). Blackmagic's own forum says it has no lens lock against slipping into digital zoom ([Blackmagic forum](https://forum.blackmagicdesign.com/viewtopic.php?f=2&t=226250)).
- **Release without shaking.** ProCam's "vibration aware" release (waits until the phone is still) and a 1-second timer are recommended; a £6 Bluetooth remote "works well with little delay"; on Android, a sound or voice trigger ([BirdForum: remote shutter release](https://www.birdforum.net/threads/remote-shutter-release.378290/); [BirdForum: Android apps](https://www.birdforum.net/showthread.php?t=323063)).
- **Pick 2× or 3× rather than 1×** to avoid the dark ring (vignette) ([BirdForum: iPhone 14 Pro review](https://www.birdforum.net/threads/iphone-14-pro-digiscoping-review.433263/)).
- **Alignment of phone and eyepiece** is the main physical struggle; solved by adapters and marking positions ([Rokslide: DIY phone scope](https://rokslide.com/forums/threads/diy-phone-scope.183087/)).

**Astro users through a telescope** (Cloudy Nights): focus the scope by eye, mount the phone, then **focus phone and scope by hand in turns**, zooming in to check; auto-focus on stars is avoided; for Moon and planets some use the stock camera with an exposure slider ([Cloudy Nights: NightCap long exposure](https://www.cloudynights.com/topic/693694-nightcap-long-exposure-mode-for-iphone/?p=9970641); [Cloudy Nights: smartphone astrophotography](https://www.cloudynights.com/topic/549926-smartphone-astrophotography/page-68)).

**Bird photographers with dedicated cameras** rate **pre-capture** (frames saved from before the full press) highly: Nikon calls Pre-Release Capture an advantage for take-offs; an OM System user calls Pro Capture "the decisive advantage for birds in flight"; a user owning both says it is "the one thing the OM-1 does better than the Z9" ([Nikon USA](https://www.nikonusa.com/learn-and-explore/c/tips-and-techniques/the-z-9-pre-release-burst-advantage); [Michael Guthmann](https://michaelguthmann.de/en/om-1-settings-bird-photography); [BCG forum](https://bcgforums.com/threads/nikon-z9-precapture-reality.43073/); [Jason Odell](https://jasonodell.substack.com/p/friday-postcard-heron-launch)). Complaints: focus loses small fast birds after take-off, and JPEG-only output on Nikon. Buying guides put **autofocus/subject tracking first and burst rate second** for birds, but these are editorial, not surveys ([Amateur Photographer](https://amateurphotographer.com/buying-advice/best-cameras-for-bird-photography/)).

---

## 3. How people hold and touch phones (facts)

| Finding | Numbers | Source |
|---|---|---|
| Grips in public use | Of 780 people touching the screen: **49% one hand, 36% cradled, 15% two hands**; one hand: 67% right thumb, 33% left; two-handed use 90% portrait | [Hoober 2013, UXmatters](https://www.uxmatters.com/mt/archives/2013/02/how-do-users-really-hold-mobile-devices.php) (1,333 observations) |
| Thumb use and grip changes | **75% touch with one thumb**; fewer than 50% hold with one hand; people **change grip often, without noticing**, so they cannot predict their own behaviour | [Hoober 2017, UXmatters](https://www.uxmatters.com/mt/archives/2017/03/design-for-fingers-touch-and-people-part-1.php) (1,300+ plus 651 observations) |
| Where touches are accurate | **Centre best** (targets can be 7 mm); **corners worst** (about 12 mm); primary content in the middle, secondary actions along top and bottom edges, tertiary in menus | Same, Hoober 2017 |
| The often-copied "thumb zone" drawings | Hoober later said his 2013 reach drawings were **inaccurate and should be ignored** | Editor's note on [Hoober 2013](https://www.uxmatters.com/mt/archives/2013/02/how-do-users-really-hold-mobile-devices.php) |
| Thumb reach depends on hand size, grip and phone size | A predictive model, the standard academic reference | [Bergstrom-Lehtovirta & Oulasvirta, CHI 2014](https://dl.acm.org/doi/10.1145/2556288.2557354) |
| Portrait share in general use | iPhone users in portrait about 97% of the time; Android 94% at 6.5" | [ScientiaMobile 2017](https://scientiamobile.com/smartphone-and-tablet-portrait-orientation-usage-2017-q3/) |
| Photo orientation | **No reliable recent data found.** A 2015 study of 857 mobile videos found 87% landscape (old, small) | [Seo et al. 2015](https://journals.sagepub.com/doi/10.1155/2015/396276) |
| Shutter button reach (camera-specific) | 8 of 12 interviewees with motor impairments had trouble pressing the on-screen shutter; button placement decided whether they shot portrait or landscape; a button at one end acts "like a fulcrum" and amplifies tremor; authors recommend an **adjustable shutter button**, useful also for one-handed use with luggage or gloves | [Mott et al., CHI 2018](https://cutrell.org/papers/Mott-CHI2018-MotorPhoto.pdf) |
| Minimum touch target | iOS: 44 × 44 points (Apple HIG; general knowledge, the page text could not be fetched to quote) | [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) |

**Hidden controls and gestures:**

- Hiding navigation behind a menu icon cut discoverability by **more than 20%** and raised perceived difficulty by 21% (179 participants, 6 sites, phone and desktop) ([NN/g, Pernice & Budiu 2016](https://www.nngroup.com/articles/hamburger-menus/)).
- Gestures are "invisible"; NN/g's testing "never saw people spontaneously trying other gestures to figure out if the interface supports them"; advice: rely only on tap and drag, and add tips when a gesture exists ([Norman & Nielsen 2010, ACM Interactions](https://doi.org/10.1145/1836216.1836228); NN/g mobile report as quoted by [ignorethecode](https://ignorethecode.net/blog/2010/05/30/nielsen_and_norman_on_gestures/), secondary).

**Physical buttons and haptics:**

- **Apple Camera Control (iPhone 16+)**: reviews are mostly negative: "laggy" launch, uncomfortable to press for photos, "selecting camera settings with it is slower than just tapping the screen" ([BGR](https://www.bgr.com/tech/iphone-16-camera-control-might-be-apples-worst-new-feature-in-years/); [Mac Observer](https://www.macobserver.com/news/users-on-camera-control-disgrace-gimmicky-hard-to-press/); [PhoneArena](https://www.phonearena.com/news/iPhone-16-Camera-Control-button-the-most-un-Apple-Apple-thing-ever_id163143)). In iOS 26 the light-press adjustment gesture is **off by default**, reportedly because it caused accidental input ([CNET via AOL](https://www.aol.com/articles/im-finally-using-iphone-17-220000645.html); one hands-on source, no Apple statement). Only **1.5%** of 3,500 iPhone owners named a missing Camera Control as a reason not to buy the 16e ([SellCell, March 2025](https://www.sellcell.com/blog/iphone-16e-survey/)). No usage statistics were found; a rumour that Apple would drop it was called "sketchy" ([GSMArena](https://www.gsmarena.com/newscomm-69112.php)).
- **Sony Xperia's two-stage (half-press) shutter button** is repeatedly named by reviewers and owners as a reason to buy: it handles "like a compact camera", helps a stable grip, especially in landscape ([Camera Lookout](https://cameralookout.com/sony-xperia-1-vi-review/); [DPReview forum](https://www.dpreview.com/forums/thread/4546583)). Niche: reviewers say casual users may not care.
- **Grip accessories with a physical shutter** (ShiftCam SnapGrip, Leica LUX Grip) keep selling and being reviewed; reviewers credit the feeling of a real camera largely to the physical shutter ([Trusted Reviews](https://www.trustedreviews.com/reviews/shiftcam-snapgrip); [TechRadar](https://www.techradar.com/phones/phone-accessories/leicas-new-iphone-camera-grip-could-have-been-great-but-comes-with-3-frustrating-drawbacks)). No sales figures found.
- **Haptics:** feedback by touch improved tapping accuracy by 10% (vibration) to 15% (physical) and drag accuracy on small targets by over 50%, most where the finger hides the change ([CHI 2019](http://library.usc.edu.ph/ACM/CHI2019/1proc/paper373.pdf)); a slider was set without looking at 8.1% error ([CHI 2022](https://dl.acm.org/doi/fullHtml/10.1145/3491102.3501872)). Neither study is about cameras.

---

## 4. Polls on manual controls, RAW, presets and modes (facts)

All are self-selected reader polls on enthusiast sites, so they **overstate** interest in manual control compared with all phone users. No representative survey was found.

| Poll | Result | Source |
|---|---|---|
| "What's more important to you when shooting photos?" (Android Authority, Dec 2026, 836 votes) | Ready-to-go presets **35.3%**; detailed manual mode **26.9%**; presets with full control and the ability to remove them **26.0%**; RAW and manual editing **11.8%** | [Android Authority](https://www.androidauthority.com/smartphone-camera-manual-vs-auto-mode-poll-results-3742087/) |
| "Do you use manual mode?" (Android Authority, May 2019, ~30,000 votes) | Most "only sometimes"; rarely **29.5%**; never **24%**. Main reason given: **it takes time to set up** | [Android Authority](https://www.androidauthority.com/smartphone-manual-camera-mode-poll-results-982512/) |
| Manual/"pro" mode (PhoneArena, ~2017, 1,680 votes) | Love it 50%; very rarely 29%; not for me 20% | [PhoneArena](https://www.phonearena.com/news/Poll-results-manual-camera-controls--not-for-everybody_id99096) |
| AI scene modes (Android Authority, 15,800+ votes) | **53% never use them**; 27% sometimes; 20% always | [Android Authority](https://www.androidauthority.com/phone-camera-ai-mode-poll-results-2733352/) |
| Panorama (Android Authority, ~1,500 votes) | Over 50% never or not in a year; 14.5% regular | [Android Authority](https://www.androidauthority.com/panorama-mode-poll-results-1228372/) |
| Astrophotography mode (Android Authority, Apr 2022, 1,000+ votes) | Must-have among several 41%; won't buy without it 16%; nice to have 38%; don't care 5% | [Android Authority](https://www.androidauthority.com/astrophotography-mode-smartphone-poll-results-3154695/) |
| ProRAW use | A blog claims 12% of iPhone photographers regularly use ProRAW (an "Adobe 2024 survey" that could **not be confirmed**) | [frameandfocal](https://frameandfocal.com/post-processing/iphone-raw-photos), unverified |
| People over 50 using phone cameras | Many camera-app functions are "not understood or used even by young people" (survey + interviews) | [HCII 2020](https://link.springer.com/chapter/10.1007/978-3-030-49760-6_20) |

**Not found:** any poll on bracketing, level indicators, aspect ratios, zebras or focus peaking use on phones.

---

## 5. What was looked for and not found (facts)

- Reddit digiscoping/birding/astro threads (blocked for the research tools).
- Any survey of digiscopers or of birders' phone use.
- Usage figures for Apple's Camera Control.
- User demand data for a level, bracketing or aspect-ratio choice on phones.
- A study of photo orientation (portrait vs landscape) on modern phones.
- A usability study of camera-app interfaces for the general public.

---

## 6. (a) Features users value most (judgment on the facts above)

| Rank | Feature | Evidence | Where |
|---|---|---|---|
| 1 | **Speed and reliability**: fast start, no shutter delay, fast lens/mode change, no crashes, photos always saved | **Strong** (4 of 5 sampled apps; developers confirm the cause) | §1 |
| 2 | **Manual control + RAW** for the enthusiasts who install a pro app | **Strong** within pro-app users (praise for all 5); **weak** for phone users in general (polls: 12% prefer RAW) | §1, §4 |
| 3 | **Presets / good results without setting up** | **Moderate** (two polls: 61% prefer presets in 2026; "takes time to set up" in 2019) | §4 |
| 4 | **Lens lock** (digiscoping) | **Moderate** (many forum threads, consistent; mostly older) | §2 |
| 5 | **Shake-free release**: remote, clicker, wait-for-still, timer | **Moderate** (forums) | §2 |
| 6 | **Capture before the press** (pre-capture / pre-roll) | **Moderate** for bird photographers with dedicated cameras; **not tested** for phones | §2 |
| 7 | **Manual focus that works through optics** (hand focus, zoom-in check) | **Moderate** (Cloudy Nights, NightCap complaints) | §1, §2 |
| 8 | **Night/astro results** | **Moderate** (poll 57% must-have or won't buy without; NightCap praise and Moon complaints) | §1, §4 |
| 9 | Level, bracketing, aspect ratio, zebras | **No user evidence found** (offered by apps, not asked for in sampled reviews) | §5 |

## 7. (b) UI-access patterns, best and worst (judgment on the facts above)

**Rated best:**

- **Visible controls in reach**: main actions along the bottom edge and near the middle, not in corners (Hoober: centre most accurate, corners need 12 mm). **Strong** for touch accuracy; **weak** for camera-specific evidence.
- **Physical shutter that feels like a camera**: volume button, Bluetooth clicker, grip button, half-press to focus. **Moderate** (forums, Xperia reviews, grip reviews, CHI 2018).
- **Ready-made configurations** instead of setting dials each time. **Moderate** (polls).
- **Adjustable / movable shutter position** (left/right hand, landscape). **Moderate** (CHI 2018; Open Camera and Halide offer it; Open Camera's version confused users upside down on a gimbal).

**Rated worst:**

- **Hidden gestures and buried options** ("2 days of research" to find pro mode; Halide "confusion of quick and gesture changes"; NN/g 20%+ loss). **Strong**.
- **Lag on open or between shots**. **Strong**.
- **Touch-sensitive hardware that fires by accident** (Camera Control light-press, now off by default). **Moderate**.
- **Leaving the camera to change a setting** (Blackmagic LUTs in settings). **Weak** (one theme in reviews).

**Unclear:** portrait versus landscape for photos (no good data); one-handed versus two-handed for *camera* use (general phone data only; people switch grip constantly, so a design must work in more than one grip).

---

## 8. (c) What this means for justScope: updated ranking (judgment)

**Facts it rests on:** sections 1–4. **Judgment:** the ranking, and how it maps to justScope.

**Confirmed already done (no action, but protect them):** lens lock, Steady (wait for still), volume and clicker shutter, remote, manual focus with peaking and loupe, Stack/Lucky for night. These are exactly what digiscopers ask for (§2). Any new feature must not slow them down or hide them.

| New rank | Item | Earlier rank | Evidence | Why it moved |
|---|---|---|---|---|
| 1 | **Video pre-roll** (10–60 s before the press), building on the 2-s photo pre-capture | 3 | Moderate | Bird photographers' strongest-praised camera feature is "capture before you press"; justScope users are birders |
| 2 | **Speed as a feature**: measure time to first frame, shutter-to-saved, switch times on both test phones; fix the worst; show them in diagnostics | — (new) | Strong | Top complaint against every comparable app; justScope uses manual exposure, which loses Apple's zero shutter lag (§1), so we are exposed to the same problem |
| 3 | **Ready-made presets carried by Mount type** (Scope / Tripod / Handheld) | 1 and 8 | Moderate | Users prefer presets to setting up; Mount type is the carrier, not a goal on its own |
| 4 | **No-touch shutter control**: volume up assignable, hold for focus lock, clicker defaults unchanged | 5 | Moderate | Forums and Xperia/grip evidence. **Camera Control dials dropped to "later"**: negative reviews, light press now off by default, and our test phones lack it |
| 5 | **Visible, reachable controls**: no gesture-only functions (every gesture also has a visible control), main controls bottom-centre, left/right mirror, landscape grip in Handheld | 7 | Moderate | Hidden controls fail (strong); grip changes constantly, so do not design for one grip only |
| 6 | Level indicator | 2 | Weak (no demand found) | Cheap; keep, but not on evidence |
| 7 | Exposure bracketing | 4 | Weak | Nobody in sampled reviews or forums asked |
| 8 | Aspect ratio + frame guides | 6 | Weak | Same |
| 9 | Other lenses in no-scope mounts | 9 | Weak–moderate | Digiscopers want the opposite (one lens); only relevant off-scope |
| 10 | Focus bracketing | 10 | Weak | Unchanged |

**Also from the evidence (judgment):**

- **Reliability is part of value**: lost photos, settings changed by updates and crashes are named in 4 of 5 apps. justScope's existing self-checks and logs are the right direction; add "photo saved" verification to the always-on log if not already there.
- **Moon through a scope** is a real gap users feel in NightCap; justScope's Lucky and Stack are well placed. Worth saying plainly in the App Store text (judgment, untested demand).
- **Help where gestures exist**: a one-line tip the first time a gesture is available (NN/g's advice).

**Where evidence is thin:** no digiscoper survey; Reddit not covered; app-review samples are small (about 10 per store page); polls are self-selected; nothing found on level/bracketing/aspect-ratio demand; pre-capture evidence comes from dedicated cameras, not phones.

---

## 9. (d) What we can measure ourselves with the tester

**Diagnostics to log (both apps, always on, no personal data):**

1. **Time to first live frame** after launch (cold and warm), and after returning from background.
2. **Shutter-to-saved time** per mode (Single, Burst, Stack, RAW, Video stop), and **time from press to the frame actually used** (true shutter lag).
3. **Control use counts**: which controls and panels are opened, how often, how deep (taps to reach), and which are never touched in a session.
4. **Shutter source**: on-screen button, volume down, volume up, clicker, remote, timer, Steady, motion trigger.
5. **Orientation and grip proxy**: portrait/landscape at each shot; where on screen the shutter tap landed (distance from the button centre; misses).
6. **Abandoned shots**: shutter pressed then cancelled, or a mode opened and closed with no shot.
7. **Save failures and retries**, crashes, and the setting state at the time.
8. **Preset/framing use**: shots taken with a ready-made configuration versus changed settings.
9. **Pre-capture use**: how often the saved frame is one from *before* the press (shows whether pre-roll would pay).

**Questions to ask the tester (short, after a real outing):**

1. Which three controls did you use most? Which did you look for and not find?
2. Did you ever miss a shot? What happened (too slow, wrong setting, bird left, phone moved)?
3. Did you hold the phone in one hand, two hands, or only on the scope? Portrait or landscape?
4. Did you press the screen, a volume button, the clicker or the remote, and why?
5. Would you rather pick a ready-made setup or set things yourself? Which setups would you want?
6. Would "save the last 10 seconds of video" have helped today? How many seconds?
7. Was anything slow enough to annoy you? Where?
8. Did anything happen that you did not expect (a setting changed, a photo missing)?

---

## 10. Uncertainties

- Reddit could not be read; a manual look at r/digiscoping and r/birding threads would fill the biggest gap.
- App-store samples are the ~10 reviews each store page shows; counts in §1 are across five apps, not across all reviews.
- Several forum threads are 2–7 years old; phones and apps have changed.
- The Camera Control "off by default" claim comes from one hands-on article.
- Pre-capture's value is shown for dedicated cameras; whether phone users through a scope get the same benefit should be measured (§9, item 9).
