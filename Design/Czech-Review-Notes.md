# Czech Review Notes: entries for the operator to confirm

**File:** Design/Czech-Review-Notes.md
**Description:** The Czech entries the 2026-12-25 parity review was genuinely unsure about, on every surface (iPhone/iPad/Mac catalogs, Android strings, the browser remote, the Android manual): the English, the Czech now shipped, and why it is uncertain. Everything else was reviewed against the English and `Design/Czech-Glossary.md` and marked translated. Change an entry here and in the strings together.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity)
**Created:** 2026-12-25
**Last Updated:** 2026-12-29
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): Lucky saved message without a target; Lucky target names. Before that (czech-code)

Form of address everywhere: polite "vy" ("Klepněte…"), buttons in the infinitive, status lines as participles.

## Needs a decision (not only wording)

| English | Czech now | Why |
|---|---|---|
| ~~High / Low (iPhone: one text for both the haze filter level and the motion-trigger sensitivity)~~ | haze Vysoký / Nízký, sensitivity Vysoká / Nízká | **Done 2026-12-25 (czech-code):** separate keys `haze.level.*` and `motion.sensitivity.*` in `ShownText.swift`, English unchanged; checked by `Tools/ReadyMade/ReadyMadeCheck`. |
| ~~Ready-made configurations Moon, Planets, Stars, Night scene, Action (both apps)~~ | Měsíc, Planety, Hvězdy, Noční scéna, Akce | **Done 2026-12-25 (czech-code):** each carries a stable id (`ReadyMadeConfigurations.swift`, Android `ReadyMade` in `Setups.kt`) and is shown in the viewing phone's language; the stored English name stays the key. Saved lists get the ids once (an entry named exactly "Moon" etc.), logged. Renaming one makes it the user's own name. The Android manual now uses the Czech names. |
| Settings (top-bar button for framings and configurations) | Nastavení | Same word as the system Settings app. Chosen to match the English and Android; the alternative "Předvolby" (presets) would avoid the clash. |

## Wording to confirm

| English | Czech now | Why |
|---|---|---|
| %@ – setup not recorded: %@ | %1$@ – údaje o nastavení nezaznamenány: %2$@ | "setup" here is the caption data (framing, configuration) written into the photo. |
| Setup record / This photo carries no setup record. | Záznam nastavení / Tato fotka nemá záznam nastavení. | Same "setup" question; now the same words as Android. |
| … on this %@ (iPhone/iPad filled in) | … na tomto zařízení (%@) / Povolit Fotky na zařízení %@ | "na tomto iPhone" would be the wrong case; the device name is put in brackets instead. Correct but a little formal. |
| Colour view | Zobrazení barev | Picker in the Colour tab; the exact meaning of its choices was not checked on a device. |
| Level (scope aim calibration method) | Vodováha | Next to "On a landmark" (Na orientační bod). |
| Every (Repeat interval) | Interval | Not literal; "Každých 1 min" reads wrongly. Same on both apps. |
| Detail (picture slider) | Detaily | As Snapseed's Czech; "Kresba" is the photographic alternative. Same on both apps. |
| Arriving (Review, a photo still being received) | Přichází | "Přenáší se" may read better. |
| Burst taken (Android slider 5–30) | Snímky v sérii | |
| Saved Lucky: best %1$d of %2$d (Android) / Saved Lucky: best %lld of %lld (iPhone; E30 2026-12-29: no target named) | Lucky uloženo: nejlepší snímky %1$d z %2$d / Uloženo: Lucky (nejlepší snímky: %1$lld z %2$lld) | Grammatical for any count, a little stiff; the two apps differ slightly. |
| Lucky targets Whole picture / Small bright object, hints "Moon, landscape, large subjects" / "Planet, distant light" (E30) | Celý obraz / Malý jasný objekt; "Měsíc, krajina, velké objekty" / "Planeta, vzdálené světlo" | The operator's wording (2026-12-29). "Malý jasný objekt" is the longest choice; it fits 320 pt / 320 dp beside "Celý obraz". |
| Bright +%1$d (Android) | Jas +%1$d | Possibly vague. |
| Fit (Android last-photo viewer) | Přizpůsobit | May need "obrazovce". |
| Shoot (tab) | Focení | The remote page said "Snímání" before; now "Focení" everywhere. |
| Record location and direction (switch, quoted in the location permission text) | Zaznamenat polohu a směr | The permission text must keep quoting the switch's exact label. |
| Manual: Windows "Network profile type › Private network" | Typ síťového profilu › Privátní síť | Believed to be Windows 11's Czech wording; not seen on a real system. |
| Manual: Google Photos "Collections" | Fotky Google → Sbírky | Not checked on a phone. |

## Glossary items still marked ⚑ in `Design/Translation-Glossary.md`

Jeden (Single), Série (Burst), Skládání (Stack), Spoušť (Trigger), Sestava (Framing), Jasný náhled (Bright view), Kontrola (Review), Ostření dalekohledu (Scope focus), Temné snímky (Dark frames), Opar (Haze), Klid (Steady), Ovladač (remote), Sestavení (Build). They are used consistently everywhere; a change is one glossary line plus a search across the four surfaces.
