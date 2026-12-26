# Translation Glossary: German, Portuguese (Portugal), Czech

**File:** Design/Translation-Glossary.md
**Description:** The terms to decide before justScope's first three languages ship. For each one: whether it is kept in English or translated, the recommendation for each language with the reason, and whether a native speaker must decide. The machine drafts in `DigiScope/Localizable.xcstrings` and `DigiScope/InfoPlist.xcstrings` follow this glossary; every draft entry stays "needs review" until a native speaker has checked it (Build 7 step 2).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-09)
**Created:** 2026-12-15
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt, 2026-12-26): per-language glossaries for German and Portuguese; every text drafted in both, including the App Intents and Mac remote texts

## Per-language glossaries (2026-12-26)

The fixed words per language, for every surface (iPhone, iPad, Mac, Android, the browser remote), are now in `Design/German-Glossary.md`, `Design/Portuguese-Glossary.md` and `Design/Czech-Glossary.md`; this file keeps the reasons behind the main choices. On 2026-12-26 every text in the catalogs got a German and a Portuguese draft, including the App Intents / Siri texts and the Mac remote (Czech already had them), and a pass brought the older drafts in line with the register (German "du", not "Sie") and the device words ("iPhone", not "Telefon"/"telemóvel", in Apple texts). All German and Portuguese texts remain "needs review"; `Tools/Localization/check-translation.py` (GermanParity, PortugueseParity in `Tools/run-mac-checks.sh`) fails on a missing, English-identical or wrongly formatted draft and only warns about the pending review.

## How to read this

- **Keep** means the English word stays in every language. **Translate** gives the word per language.
- ⚑ marks the items a native speaker must decide. Everything else is a recommendation the reviewer only needs to confirm.
- The reference is Apple's own wording in that language (Camera, Photos, Settings), because users see it right next to justScope.
- Lengths matter, less than before. The five panel tabs and the shooting modes each share one row on a 320 pt phone; since Build 7 step 3 the rows shrink a long word to 75 % and wrap two words onto 2 lines, but a single long word that does not fit at 75 % still fails. The language runs (`Tools/Localization/long-language-layout.sh`) show what fits.

## Register (how the user is addressed)

| Language | Recommendation | Reason |
|---|---|---|
| German | Informal **du**, short imperatives ("Tippe auf …") | Apple's German iOS texts use du. |
| Portuguese (Portugal) | Impersonal or **você** implied, verbs in the infinitive for buttons ("Guardar", "Cancelar") | Apple pt-PT style; avoids the Brazilian forms ("salvar", "celular"). |
| Czech | Formal plural imperative ("Klepněte na …") | Apple's Czech iOS texts use it. |

⚑ The operator reviews Czech. A native speaker confirms the German and Portuguese register.

## Product and mode names

| Term (English) | Keep or translate | German | Portuguese (Portugal) | Czech | Reason |
|---|---|---|---|---|---|
| justScope | Keep | justScope | justScope | justScope | Product name. |
| Single (mode) | Translate | Einzeln | Simples | Jeden | A mode for one photo per press. Apple's Camera has no exact match. ⚑ |
| Burst | Translate | Serie | Rajada | Série | Apple: de "Serienaufnahme", pt-PT "Disparo contínuo", cs "Sekvenční snímání"; the short forms fit the segmented control. pt-PT "Contínuo" did not fit the 320 pt mode row (2026-12-26) and became "Rajada" ("modo rajada"). ⚑ |
| Stack | Translate | Stapel | Pilha | Skládání | Astrophotography terms: de "Stacking/Stapeln", cs "skládání snímků". The pt-PT "Pilha" is literal; "Empilhar" is the verb. ⚑ |
| Video | Translate | Video | Vídeo | Video | As Apple. |
| Lucky (lucky imaging) | Keep | Lucky | Lucky | Lucky | Established astronomy term, used untranslated by amateur astronomers in all three languages. |
| Repeat | Translate | Wiederholen | Repetir | Opakovat | Plain verb, also the sheet title. |
| Trigger (motion trigger) | Translate | Auslöser | Disparo | Spoušť | Photography wording for what fires the shutter. ⚑ (de "Auslöser" also means the shutter button; "Bewegungsauslöser" in long texts.) |
| Setups | Translate | Setups | Montagens | Sestavy | German photographers use "Setup" as a loanword; pt-PT and cs need native words. ⚑ |
| Framing (a saved scope, eyepiece, adapter combination) | Translate | Aufbau | Montagem | Sestava | It names the physical rig, not the picture's framing. ⚑ The most important term to check. |
| Configuration (saved camera settings) | Translate | Konfiguration | Configuração | Konfigurace | Standard words. |
| Enhanced / Original (live view) | Translate | Verbessert / Original | Melhorado / Original | Vylepšený / Původní | Apple Photos uses "Original" in all three. |
| Bright view | Translate | Helle Ansicht | Vista clara | Jasný náhled | Screen-only brightening. ⚑ |
| Review (the photo module) | Translate | Prüfen | Rever | Kontrola | ⚑ |
| Scope focus (helper for turning the scope's own focus knob) | Translate | Fokushilfe | Focagem do telescópio | Ostření dalekohledu | Added 2026-12-16. German names what it does ("focus aid"); pt-PT and cs say whose focus it is. ⚑ |
| Peaking (the panel switch) | Keep | Peaking | Peaking | Peaking | Short form of focus peaking, as camera apps show it. |
| Assistants (Claude, ChatGPT … connected to justScope) | Translate | Assistenten | Assistentes | Asistenti | Added 2026-12-16. Menu names of other apps in the setup steps (Settings, Developer, MCP servers …) stay in English, as those apps show them. |
| Build (in About: the build number) | Translate | Build | Compilação | Sestavení | Added 2026-12-16. German developers and TestFlight use "Build". ⚑ |

## Photography terms

| Term | Keep or translate | German | Portuguese (Portugal) | Czech | Reason |
|---|---|---|---|---|---|
| EV, ISO | Keep | EV, ISO | EV, ISO | EV, ISO | Shown as such by Apple's Camera in all three. |
| AF, AE | Keep | AF, AE | AF, AE | AF, AE | Apple: "AE/AF-Sperre", "Bloqueio AE/AF", "Zámek AE/AF". |
| WB (white balance badge) | Keep | WB | WB | WB | A two-letter badge. The words are translated where written out: de "Weißabgleich", pt-PT "Equilíbrio de brancos", cs "Vyvážení bílé". |
| Expo (tab, short for exposure) | Translate | Belicht. | Expos. | Expoz. | Abbreviations of Apple's "Belichtung", "Exposição", "Expozice", to fit five tabs. ⚑ |
| Shutter | Translate | Verschluss | Obturador | Závěrka | Standard. The button itself is "Auslöser", "Disparador", "Spoušť". |
| Focus | Translate | Fokus | Foco | Ostření | Standard (cs uses the activity, "ostření"). |
| Zoom | Keep | Zoom | Zoom | Zoom | As Apple. |
| Loupe | Translate | Lupe | Lupa | Lupa | Standard. |
| Focus peaking | Translate | Fokus-Peaking | Focus peaking | Focus peaking | German video apps say "Fokus-Peaking"; pt-PT and cs keep the English term. |
| RAW, DNG, HEIC | Keep | RAW, DNG | RAW, DNG | RAW, DNG | File formats. |
| Dark frames | Translate | Dunkelbilder | Imagens escuras (dark frames) | Temné snímky | Astro terms. pt-PT keeps the English in brackets once. ⚑ |
| Star trails | Translate | Strichspuren | Rastos de estrelas | Stopy hvězd | Standard astro terms. |
| Timelapse | Translate | Zeitraffer | Timelapse | Časosběr | Apple: "Zeitraffer", "Timelapse" (pt-PT), "Časosběr". |
| Haze | Translate | Dunst | Neblina | Opar | ⚑ |
| Steady (timer waits until still) | Translate | Ruhig | Estável | Klid | ⚑ |

## Devices

| Term | German | Portuguese (Portugal) | Czech | Reason |
|---|---|---|---|---|
| camera phone (the phone on the scope) | Kamera-iPhone | iPhone da câmara | iPhone s kamerou | The app runs on iPhones, so "iPhone" is exact and short. Apple pt-PT says "câmara", not "câmera". ⚑ |
| remote (the iPhone or iPad that controls it) | Fernbedienung | Comando | Ovladač | Apple's words for the Apple TV Remote: "Fernbedienung", "Comando", "Ovladač". ⚑ |
| phone (generic, in tips) | iPhone | iPhone | iPhone | As above. |

## Numbers, units and formats

- Numbers, sizes and dates come from the phone's settings (Build 7 step 1). Translations keep every `%@`, `%lld` and `%1$@` placeholder exactly.
- The units s, min, MB, GB, K, px, fps and × stay as they are. German puts a space before %; the number formatting handles it.
- Plurals: German and Portuguese have one/other; Czech has one, few (2–4) and many/other (5 and more).

## What is left out

The App Intents, Siri and Shortcuts texts were left English until the spoken Siri checklist is run (plan c31140b). Since 2026-12-25 (Czech) and 2026-12-26 (German, Portuguese) they have drafts in every language, so Shortcuts shows them translated; spoken Siri phrases in those languages are still untested.

## Rows of choices that need a shorter wording at 320 pt (from the language runs)

**None at present.** Since Build 7 step 3 the rows of choices (panel tabs, mode, trigger, tap action, Save photos on, and the others) use the app's own control: each choice gets the width its words need, the text shrinks to 75 % and then wraps to 2 lines, and the Shoot tab's More… turns into a "…" symbol when the mode names need the room. With the drafts as they are, the language runs of 2026-12-16 show 0 labels cut short or broken mid-word in German, Portuguese (Portugal) and Czech, on the iPhone 13 at 320 × 693 pt and on the iPad Air M4 (/tmp/b7-3e75cc/gates/lang-de, lang-pt-PT, lang-cs). The earlier proposals ("Foto", "Mitt.", "Bx." and so on) are withdrawn, so the reviewer judges the drafts only on wording.

A future translation that does not fit is caught by the app's self-check ("layout self-check FAILED: segment label …") in the language runs; add it here with a proposed shorter word only then.
