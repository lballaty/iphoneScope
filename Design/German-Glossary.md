# German Glossary (justScope, all platforms)

**File:** Design/German-Glossary.md
**Description:** The fixed German words and the form of address for every justScope surface (iPhone, iPad and Mac string catalogs, Android `values-de`, the browser remote's `T.de`). The German texts are machine drafts: they stay "needs_review" in the catalogs (and "draft" in `android/app/src/test/resources/translation-status.txt`, on the Android branch) until a native German speaker has checked them against this list. A term changes here first and then everywhere at once. The three-language background and the reasons behind the main terms are in `Design/Translation-Glossary.md`; the Czech counterpart is `Design/Czech-Glossary.md`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt)
**Created:** 2026-12-26
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt)

## Form of address

- **Informal "du"**, decided in `Design/Translation-Glossary.md` (Register) because Apple's and Google's German system texts use du. Short imperatives: "Tippe auf …", "Schalte … ein", "Zentriere den Mond". Possessives "dein/deine". Never "Sie/Ihr" for the user (the 2026-12-26 pass replaced the few drafts that used it). "Sie" stays where it means "they/it" ("Sie werden in Fotos … verschoben").
- **Buttons and menu items use the infinitive** ("Sichern", "Löschen", "Diagnose senden", "An Okular anpassen"), as Apple does.
- **Status lines use a participle or noun without a subject** ("Foto gesichert", "Fokus gesperrt", "Bewegungsauslöser scharf").
- The app speaks about itself in the third person ("justScope braucht die Kamera").
- ⚑ A native reviewer confirms du. If the reviewer prefers Sie, it changes everywhere at once, not text by text.

## Typography

- German quotation marks „…“. Ellipsis after a space: "Wird vorbereitet …" (the drafts follow Duden; Apple writes it without the space, either is acceptable but keep one style per surface).
- Decimal comma in prose ("4,5×"); numbers filled in by the app come from the phone's locale. A space before % ("50 %").
- Units stay as they are, with a space: "5 s", "1/100 s", "MB", "fps".
- Compound nouns are written together or with a hyphen for product words ("Kamera-iPhone", "Lucky-Ziel", "iPhone-Kamera").

## Length (320 pt phones)

German runs about 30 % longer than English. Prefer the shorter of two correct words in rows and badges: "Belicht." for the Expo tab, "An"/"Aus" for on/off, "Serie" not "Serienaufnahme", "Stapel" not "Stacking". Long sentences belong in sheets and messages, where they wrap. The language runs (iPhone layout matrix, Android `layout_matrix.py --lang de`) catch a word that does not fit.

## Plurals (counts)

German has **one** and **other**. iPhone: `variations.plural` with `one`/`other`; Android `<plurals>` with `one`/`other`. Where a text has more than one number, avoid agreement ("Wiederholen %1$lld von %2$lld", "Fotos: %lld").

## Product, devices, modes

| English | German | Note |
|---|---|---|
| justScope, SearchingFool Publishing | justScope, SearchingFool Publishing | Never translated. |
| scope (spotting scope, telescope) | Spektiv | The birding word; "Teleskop" only where an astronomical telescope is meant. ⚑ |
| eyepiece | Okular | "Schrägeinblick" for an angled eyepiece. |
| adapter (phone adapter) | Adapter | |
| magnification | Vergrößerung | "×" values stay: "2,0×". |
| Fit to eyepiece | An Okular anpassen | |
| Framing (saved scope + eyepiece + adapter) / Framings | Aufbau / Aufbauten | The physical rig, not picture framing. ⚑ |
| Configuration (saved camera settings) | Konfiguration | |
| Settings (top-bar button and sheet holding framings and configurations) | Einstellungen | The system Settings app is also "Einstellungen"; texts that send the user there name the path. |
| Settings app path | Einstellungen > Datenschutz & Sicherheit > Lokales Netzwerk | Mac: "Systemeinstellungen". |
| remote (the device that controls the camera phone) | Fernbedienung | Apple's word for the Apple TV Remote. ⚑ |
| camera phone | Kamera-iPhone (iPhone/iPad/Mac texts), Kamera-Telefon (Android texts) | |
| phone (generic) | iPhone (Apple texts), Telefon (Android texts) | Never "Handy" in UI text. |
| the phone's camera | iPhone-Kamera / Telefonkamera (Android) | |
| Mac | Mac | "dieses Mac", "auf diesem Mac". |
| browser remote (Windows/any computer) | Browser-Fernbedienung | |
| Single (mode) | Einzeln | ⚑ |
| Burst | Serie | ⚑ |
| Stack (mode), stacking | Stapel, Stacking | ⚑ |
| Lucky (lucky imaging) | Lucky, Lucky Imaging | Kept: astronomy term. "Lucky-Ziel", "Lucky-Modus". |
| Video | Video | |
| Timelapse | Zeitraffer | |
| Repeat | Wiederholen | Noun and button. |
| Shoot (Android panel tab) | Foto | "Aufnahme" was cut by the ? button at 320 dp; iPhone keeps "Aufnahme", which fits there. |
| Any (no shutter limit, Android) | Frei | "Beliebig" pushed the last choice off the row at 320 dp. |
| timer chip (Android) | Timer aus / Timer %d s | "Selbstausl." wrapped at 320 dp. |
| motion trigger | Bewegungsauslöser | armed = scharf in sentences; the Android/remote button and badge say "Aktiv" ("Scharf" broke mid-word at 320 dp); disarm = entschärfen. |
| Trigger (the setting) | Auslöser | ⚑ also the shutter button. |
| Review (the photo module) | Prüfen | ⚑ |
| Scope focus (helper) | Fokushilfe | |
| Assistants | Assistenten | Menu names of other apps stay in English. |
| Build (number) / Revision | Build / Revision | |
| Release notes | Versionshinweise | |
| diagnostics | Diagnose | "Diagnose senden". |
| Field power saver | Energiesparmodus im Einsatz | |
| Save photos on | Fotos sichern auf | |
| Appearance / Theme | Erscheinungsbild / Design | |

## Photography terms

| English | German | Note |
|---|---|---|
| shutter (exposure time) / shutter button | Verschluss / Auslöser | |
| exposure / Expo (tab) | Belichtung / Belicht. | |
| exposure compensation | Belichtungskorrektur | |
| auto exposure | Belichtungsautomatik | |
| EV, ISO, AE, AF, WB, RAW, DNG, HEIC, HDR | as English | "AE/AF-Sperre" as Apple. |
| white balance | Weißabgleich | |
| focus / to focus / autofocus | Fokus / fokussieren / Autofokus | "Schärfe" for the focus score readout. |
| focus peaking, Peaking | Fokus-Peaking, Peaking | |
| zoom / loupe / grid | Zoom / Lupe / Gitter | |
| live picture | Livebild | |
| Bright view | Helle Ansicht | ⚑ |
| Enhanced / Original | Verbessert / Original | |
| dark frames | Dunkelbilder | ⚑ |
| star trails | Strichspuren | |
| haze | Dunst | ⚑ |
| Steady | Ruhig | "Warte, bis es ruhig ist …". ⚑ |
| timer | Selbstauslöser | |
| frame (one image of a sequence) | Bild | |
| photo | Foto | |
| stop (EV step) | Stufe | |
| infinity | unendlich | |
| caption | Beschriftung | |

## Actions and states

| English | German |
|---|---|
| tap / double-tap / press and hold / swipe / pinch | tippen / doppeltippen / gedrückt halten / wischen / mit zwei Fingern zoomen |
| Save / Saved | Sichern / Gesichert ("speichern" also acceptable; keep one per screen) |
| Delete | Löschen |
| Cancel / Done / OK | Abbrechen / Fertig / OK |
| Turn on / off; On / Off | Einschalten / Ausschalten; An / Aus |
| Lock / Unlock | Sperren / Entsperren |
| Pin / Unpin | Anheften / Lösen |
| Load (a configuration) | Laden |
| Send / Share | Senden / Teilen |
| Flag / Reject / Compare | Markieren / Verwerfen / Vergleichen |
| Allow (access) | Erlauben |
| Connected / Disconnected | Verbunden / Getrennt |
| waiting to send | wartet auf das Senden |

## What stays English

Logs, diagnostics and the log viewer (for support), proper nouns, the other apps' menu names in the assistant setup steps, units and abbreviations above. On iPhone, iPad and Mac the About release notes are English in every language (as for Czech).
