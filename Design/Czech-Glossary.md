# Czech Glossary (justScope, all platforms)

**File:** Design/Czech-Glossary.md
**Description:** The fixed Czech words and the form of address for every justScope surface (iPhone, iPad and Mac string catalogs, Android `values-cs`, the browser remote's `T.cs`, the Android manual). Reviewers and new texts follow this list; a term changes here first and then everywhere at once. The wider three-language background is in `Design/Translation-Glossary.md`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity)
**Created:** 2026-12-25
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8): Stop and keep (Zastavit a ponechat), Stretch (Roztažení jasu, Roztáhnout, Černý bod, Střední tóny, Bílý bod, Vyrovnat pozadí). Before that (feat/scopeui): front/back tilt (náklon vpřed a vzad, nahoru / dolů, Vodorovně). Before that (feat/scopemode): Scope / No scope (Dalekohled / Bez dalekohledu, Dalek. / Bez), lens names, level line (vodováha). Before that (E30): Lucky targets Celý obraz / Malý jasný objekt. Before that (remotebattery): battery ring captions (Kamera / Ovladač), "údaj není k dispozici". Before that (presethold): presets (předvolby). Before that (mountingmode): mounting mode (upevnění, upevňování), side buttons (boční tlačítka). Before that (driftarrow worker): drift arrow, view (záběr)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5): Shutter sound (Zvuk spouště)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ad8fccae5c0ab6d19, build 13 phone hold): Aspect ratio Auto (Automaticky), with Poměr stran and Čtverec okuláru

## Form of address

- **Polite plural "vy"** everywhere, as the Android Czech and Apple's Czech iOS texts already do: "Klepněte na …", "Zapněte …", "Vystřeďte Měsíc". Never the informal "ty" ("klepni", "zapni").
- Results of an action in the second person plural future: "Klepnutím vypnete", "Fotku pořídíte i tlačítky hlasitosti".
- **Buttons and menu items use the infinitive** ("Uložit", "Smazat", "Odeslat diagnostiku", "Přizpůsobit okuláru"), as Apple does.
- **Status lines use the passive participle or a noun**, without a subject ("Fotka uložena", "Ostření zamčeno", "Série uložena"); short-form participles agree with the noun's gender (sestava nalezena, konfigurace načtena, snímek uložen).
- The app speaks about itself in the third person ("justScope potřebuje kameru"), never "já".

## Typography

- Czech quotation marks „…“ (the English “…” become „…“). Ellipsis "…" as one character. En dash " – " between clauses.
- Decimal comma in prose ("4,5×"); numbers filled in by the app come from the phone's locale.
- Units stay as they are, with a space: "5 s", "1/100 s", "50 %", "2,0×", "MB", "fps".
- Abbreviations "zap." / "vyp." for on/off only where the row is short; full "zapnuto/vypnuto" (agreeing with the noun) elsewhere.

## Plurals (counts)

Czech has **one** (1), **few** (2–4) and **other** (0, 5 and more); **many** is for decimals and is written like "few"'s genitive-singular form ("1,5 fotky"); for whole-number counts it is never shown, so it may repeat **other**.
- iPhone: `variations.plural` with `one`, `few`, `many`, `other` on the Czech localization whenever a single `%lld` count agrees with a noun or verb.
- Android: `<plurals>` with `one`, `few`, `many`, `other` in `values-cs`, `one`/`other` in `values`.
- Where a text has more than one number, write it so nothing agrees with a count: "Série %1$lld z %2$lld", "Fotky: %lld", "Čeká na odeslání: %lld".

| Count | one | few | other |
|---|---|---|---|
| photo | 1 fotka | 2 fotky | 5 fotek |
| shot / frame | 1 snímek | 2 snímky | 5 snímků |
| stop (EV) | 1 EV / 1 clona | 2 clony | 5 clon |
| item | 1 položka | 2 položky | 5 položek |
| second | 1 sekunda | 2 sekundy | 5 sekund |
| minute | 1 minuta | 2 minuty | 5 minut |

## Product, devices, modes

| English | Czech | Note |
|---|---|---|
| justScope, SearchingFool Publishing | justScope, SearchingFool Publishing | Never translated. |
| scope (spotting scope, telescope) | dalekohled | Not "teleskop". "Ostření dalekohledu" for the scope's own focus knob. |
| eyepiece | okulár | |
| adapter (phone adapter) | adaptér | |
| magnification | zvětšení | "×" values stay: "2,0×". |
| Fit to eyepiece | Přizpůsobit okuláru | |
| eyepiece ring (the round edge of the picture) | okraj okuláru | |
| Framing (saved scope + eyepiece + adapter) | sestava | One physical rig. |
| Framings | sestavy | |
| Configuration (saved camera settings) | konfigurace | |
| Settings (the top-bar button and sheet holding framings and configurations; called "Setups" until 2026-12-19) | Nastavení | Same word on iPhone, Android and the remote. Not "Sestavy" (that is Framings). The system Settings app is also "Nastavení"; texts that send the user there name the path ("v Nastavení › justScope"), so the two do not get confused. |
| Settings (the iOS / Android Settings app) | Nastavení | Path segments as the system shows them: Nastavení › Soukromí a zabezpečení › Polohové služby. |
| remote (the iPhone/iPad/browser that controls the camera phone) | ovladač | "na ovladači", "ovladač připojen". |
| camera phone | iPhone s kamerou / telefon s kamerou (Android) | |
| Scope phone / Remote (captions under the battery rings on the remote, E5) | Kamera / Ovladač | Short captions only; the spoken (VoiceOver / screen reader) text names them in full: "Baterie iPhonu s kamerou: 82 %" (browser remote: "Baterie telefonu s kamerou: 82 %"), "Baterie ovladače: 82 %". |
| (reading) unavailable | údaj není k dispozici | "Baterie ovladače: údaj není k dispozici". |
| phone (generic) | iPhone (iOS texts), telefon (Android texts) | |
| Mac | Mac | "na tomto Macu". |
| Single (mode) | Jeden | |
| Burst | Série | "Rychlá série" for high-speed burst. |
| Stack (mode), stacking | Skládání, skládání snímků | |
| Long stack | Dlouhé skládání | |
| Lucky (lucky imaging) | Lucky | Kept: astronomy term. "Fotka Lucky", "Cíl Lucky". |
| Lucky targets: Whole picture, Small bright object (E30; were Moon, Planet) | Celý obraz, Malý jasný objekt | Hints: "Měsíc, krajina, velké objekty", "Planeta, vzdálené světlo". Messages and records never name a celestial body. |
| Video | Video | |
| Timelapse | Časosběr | |
| Repeat | Opakování (noun) / Opakovat (button) | |
| motion trigger | spoušť pohybem | armed = aktivní (aktivována), disarmed = neaktivní. |
| Trigger (the setting) | Spoušť | |
| Review (the photo module) | Kontrola | "Zkontrolovat fotky". |
| Assistants | Asistenti | Menu names of other apps (Claude, ChatGPT, Developer, MCP servers) stay as those apps show them. |
| Build (number) | Sestavení | |
| diagnostics | diagnostika | "Odeslat diagnostiku". |

## Photography terms

| English | Czech | Note |
|---|---|---|
| shutter (exposure time) | závěrka | "Rychlá závěrka", "Nejdelší automatická závěrka". |
| shutter button, the press that takes a photo | spoušť | |
| Shutter sound (the switch) | Zvuk spouště | The click of the shutter button (spoušť), not of the exposure (závěrka). |
| exposure / Expo (tab) | expozice / Expozice (tab), "expoz." only where space is tight | |
| EV, ISO, AE, AF, WB, RAW, DNG, HEIC, HDR | as English | "Zámek AE/AF" as Apple. |
| white balance | vyvážení bílé | |
| focus (noun) / to focus | ostření / zaostřit | |
| focus peaking, Peaking | focus peaking, Peaking | Kept, as camera apps show it. |
| zoom | zoom | |
| loupe | lupa | |
| grid | mřížka | |
| preview, live view | náhled, živý obraz | |
| Bright view | Jasný náhled | Screen-only brightening. |
| Enhanced / Original (live view) | Vylepšený / Původní | |
| Drift arrow (where the subject drifts in the view) | Šipka pohybu | "Opustí záběr za 38 s"; "Mimo záběr? Vystřeďte znovu". |
| view (what the scope shows, the field) | záběr | "opustí záběr", "mimo záběr". |
| night mode (red screen) | noční režim | |
| dark frames | temné snímky | Short "temné" in tight rows. |
| star trails | stopy hvězd | |
| Stop and keep (end a building-up run, save what has built up) | Zastavit a ponechat | Label over the picture: "Dlouhá expozice · snímků: 8 · 0:08" (count after a colon, no agreement). |
| Stretch (Review, faint star stacks) | Roztažení jasu (title); Roztáhnout (bottom-bar button) | Sliders: Černý bod, Střední tóny, Bílý bod, Vyrovnat pozadí; Auto; Obnovit; Uložit jako kopii; status "Roztažená kopie uložena". |
| haze | opar | |
| Steady (timer waits until still) | Klid | "Čeká se na klid…". |
| Mounting mode (phone being put on the scope; shutter off) | Režim upevnění; banner "Upevňování – spoušť vypnuta" | The banner is a status line: short participle agreeing with "spoušť" (vypnuta, not "vypnutá"). |
| side buttons (volume buttons, Camera Control) | boční tlačítka | "Fotit bočními tlačítky". |
| Scope / No scope (the mode switch, E23) | Dalekohled / Bez dalekohledu; short "Dalek." / "Bez" | Operator may revise (E23 Q6). "Režim nepřepnut během …" when a switch is refused. |
| lens (the phone's ultra wide, main, telephoto) | objektiv: ultraširoký, širokoúhlý (hlavní), teleobjektiv | "Objektiv: …" on the Zoom tab. |
| level line (No scope) | vodováha | |
| Aspect ratio (photos) and its choices | Poměr stran; Automaticky (Auto, Scope's default), Čtverec okuláru (Eyepiece square); 4:3, 3:2, 16:9, 1:1 unchanged | "Automaticky" is an adverb, as the choice label (not "Automatický"); the note under it: "Jen fotky: video a časosběr zůstávají celé." |
| front/back tilt (No scope, under the level line) | náklon vpřed a vzad; "4,5° nahoru" / "4,5° dolů", "Vodorovně" | The camera's up/down angle. "Kamera míří …" for VoiceOver/TalkBack. |
| timer | časovač | |
| frame (one image of a burst/stack) | snímek | |
| photo | fotka | "snímek" when it means one frame of a sequence. |
| exposure lock | zámek expozice | |
| overexposed (blown) | přepal | |
| noise | šum | |
| sharpest | nejostřejší | |
| align (frames) | zarovnat | |
| crop | oříznutí / oříznout | |
| caption (photo description) | popisek | |

## Actions and states

| English | Czech |
|---|---|
| tap / double-tap / press and hold / swipe / pinch | klepnout / dvakrát klepnout / podržet / přejet prstem / roztáhnout či stáhnout prsty |
| Save / Saved | Uložit / Uloženo (uložena, uložen) |
| Delete | Smazat |
| Cancel / Done / OK | Zrušit / Hotovo / OK |
| Turn on / off | Zapnout / Vypnout |
| Lock / Unlock | Zamknout / Odemknout |
| Pin / Unpin (quick choice) | Připnout / Odepnout (rychlá volba) |
| Load (a configuration) | Načíst |
| Presets (the shutter hold's list of configurations) | Předvolby (one: předvolba) |
| Send | Odeslat |
| Allow (access) | Povolit |
| Connected / Disconnected | Připojeno / Odpojeno (agreeing with the noun) |
| waiting to send | čeká na odeslání |
| not found | nenalezen(a, o) |
