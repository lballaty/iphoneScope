# Translation Glossary: German, Portuguese (Portugal), Czech

**File:** Design/Translation-Glossary.md
**Description:** The terms to decide before justScope's first three languages ship. For each one: whether it is kept in English or translated, the recommendation for each language with the reason, and whether a native speaker must decide. The machine drafts in `DigiScope/Localizable.xcstrings` and `DigiScope/InfoPlist.xcstrings` follow this glossary; every draft entry stays "needs review" until a native speaker has checked it (Build 7 step 2).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-09)
**Created:** 2026-12-15
**Last Updated:** 2026-12-15
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-09)

## How to read this

- **Keep** means the English word stays in every language. **Translate** gives the word per language.
- ⚑ marks the items a native speaker must decide. Everything else is a recommendation the reviewer only needs to confirm.
- The reference is Apple's own wording in that language (Camera, Photos, Settings), because users see it right next to justScope.
- Lengths matter. The five panel tabs and the shooting modes share one row on a 320 pt phone (segmented controls cannot shrink their text), so short words win. The long-language run (`Tools/Localization/long-language-layout.sh`) shows what fits.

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
| Burst | Translate | Serie | Contínuo | Série | Apple: de "Serienaufnahme", pt-PT "Disparo contínuo", cs "Sekvenční snímání"; the short forms fit the segmented control. ⚑ |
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

The App Intents, Siri and Shortcuts texts (110 used only there) stay English until the spoken Siri checklist is run (plan c31140b).

## Segmented controls that are too long at 320 pt (from the language runs)

The language runs (2026-12-15, iPhone 13 at 320 × 693 pt; screenshots in /tmp/b7-lang-de, /tmp/b7-lang-pt-PT, /tmp/b7-lang-cs) show these segments cut short ("Ein…"). A segmented control cannot shrink or wrap its text, so the fix is a shorter word. Proposed shorter wordings for the reviewer (about 5 letters fit per segment); the iPad has room for the drafts as they are.

| Control (English) | German draft → proposal | Portuguese draft → proposal | Czech draft → proposal |
|---|---|---|---|
| Panel tab Shoot | Aufnahme → **Foto** | Captura (fits) | Focení (fits) |
| Mode: Single | Einzeln → **Foto** | Simples → **Foto** | Jeden → **Foto** |
| Mode: Burst | Serie (fits) | Contínuo → **Rajada** | Série (fits) |
| Mode: Stack | Stapel → **Stack** | Pilha (fits) | Skládání → **Stack** |
| Mode: Video, Lucky | fit once the others are shorter | fit | fit |
| Trigger: Low / Med / High | Niedrig → **Ger.**, Mittel → **Mitt.** | Baixo → **Bx.**, Médio → **Méd.** | Nízký → **Níz.**, Vysoký → **Vys.** |
| Tap: Focus + expo | Fokus + Belicht. → **Beides** | Foco + expos. → **Ambos** | Ostření + expoz. → **Obojí** |
| Save photos on: Camera phone | Kamera-iPhone (fits) | iPhone da câmara → **Câmara** | iPhone s kamerou → **Kamera** |

⚑ Each needs a native speaker's yes: an abbreviation such as "Mitt." may read badly to them, and "Foto" for Single only works if it is clear next to "Serie" and "Video". A label beside a control ("Wiederholen") was fixed in the app instead (it now takes the width it needs).
