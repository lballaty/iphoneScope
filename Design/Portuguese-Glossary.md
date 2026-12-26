# Portuguese (Portugal) Glossary (justScope, all platforms)

**File:** Design/Portuguese-Glossary.md
**Description:** The fixed European Portuguese (pt-PT) words and the form of address for every justScope surface (iPhone, iPad and Mac string catalogs, Android `values-pt-rPT`, the browser remote's `T.pt`). The texts are machine drafts: they stay "needs_review" in the catalogs (and "draft" in `android/app/src/test/resources/translation-status.txt`, on the Android branch) until a native European Portuguese speaker has checked them against this list. A term changes here first and then everywhere at once. Background and reasons for the main terms: `Design/Translation-Glossary.md`; the Czech counterpart is `Design/Czech-Glossary.md`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt)
**Created:** 2026-12-26
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt)

## Form of address

- **European Portuguese, formal third person ("você" implied, never written)**, as Apple's and Google's pt-PT texts: "Toque em …", "Abra o justScope", "Permita que o justScope …", "Tente de novo". Possessive "a sua / o seu". Never "tu" forms ("toca", "abre"), never Brazilian forms.
- **Buttons and menu items use the infinitive** ("Guardar", "Apagar", "Enviar diagnóstico", "Ajustar à ocular").
- **Status lines use a participle or noun** ("Fotografia guardada", "Foco bloqueado", "Disparo por movimento armado").
- Continuous actions with "a + infinitive", the pt-PT form: "A preparar diagnóstico…", "À procura de um iPhone…" (never the Brazilian gerund "preparando").
- The app is masculine with the article: "o justScope precisa de …".
- ⚑ A native reviewer confirms the register.

## Portugal, not Brazil

| Use (pt-PT) | Not (pt-BR) |
|---|---|
| fotografia (UI); "foto" only where space is very tight | foto |
| guardar | salvar |
| câmara | câmera |
| ecrã | tela |
| telemóvel (Android texts only; iPhone texts say "iPhone") | celular |
| ficheiro | arquivo |
| definições | configurações (for the Settings app; "configuração" stays for justScope's saved camera settings) |
| partilhar | compartilhar |
| apagar | excluir / deletar |
| utilizador | usuário |
| transferir | baixar |
| aspeto, direção, atual (post-1990 spelling, used in Portugal) | aspecto, direcção, actual (old spelling) |
| "a fazer" (estar a + infinitive) | "fazendo" |

## Typography

- Quotation marks «…» are standard in pt-PT print; Apple pt-PT uses "…". The drafts use no quotation marks around UI names and write the name as shown (Enviar diagnóstico, no menu ⋯); keep that.
- Ellipsis "…" as one character, no space before it. Decimal comma ("4,5×"); numbers filled in by the app come from the locale. Units with a space: "5 s", "MB", "50 %".

## Length (320 pt phones)

Portuguese runs about 20–30 % longer than English. Prefer short forms in rows and badges: "Desl."/"Ligado", "Expos." for the Expo tab, "Rajada", "Pilha". The layout runs catch a word that does not fit.

## Plurals (counts)

pt-PT uses **one** and **other** (CLDR also has "many" for very large decimal numbers; not needed for whole-number counts). iPhone `variations.plural` one/other; Android `<plurals>` one/other.

## Product, devices, modes

| English | pt-PT | Note |
|---|---|---|
| justScope, SearchingFool Publishing | o justScope, SearchingFool Publishing | Never translated. |
| scope (spotting scope, telescope) | telescópio | Also used by birders for a spotting scope in Portugal; "luneta" is an alternative ⚑. |
| eyepiece | ocular (f.) | "ocular angular" for an angled eyepiece. |
| adapter | adaptador | |
| magnification | ampliação | |
| Fit to eyepiece | Ajustar à ocular | |
| Framing / Framings | montagem / montagens | The physical rig. ⚑ Never "enquadramento" (that is picture framing). |
| Configuration | configuração | |
| Settings (top-bar button and sheet) | Definições | The system app is also "Definições"; Mac: "Definições do Sistema". |
| Settings app path | Definições > Privacidade e segurança > Rede local | |
| remote | comando | Apple's word for the Apple TV Remote. ⚑ |
| camera phone | iPhone da câmara (Apple texts), telemóvel da câmara (Android texts) | |
| phone (generic) | iPhone (Apple texts), telemóvel (Android texts) | |
| browser remote | comando no navegador | |
| Single / Burst / Stack | Simples / Rajada / Pilha | ⚑ "Rajada" (f., "modo rajada", "rajada rápida") replaced "Contínuo" on 2026-12-26: the mode row did not fit at 320 pt (layout self-check). "Empilhar"/"empilhamento" for the activity. |
| Lucky | Lucky | Kept. "Alvo Lucky", "modo Lucky". |
| Video / Timelapse | Vídeo / Timelapse | |
| Repeat | Repetir | Noun and button. |
| motion trigger | disparo por movimento | armed = armado, disarm = desarmar. |
| Trigger (setting) | Disparo | ⚑ |
| Review (photo module) | Rever | ⚑ |
| Scope focus (helper) | Focagem do telescópio | |
| Assistants | Assistentes | |
| Build / Revision | Compilação / Revisão | |
| Release notes | Notas da versão | |
| diagnostics | diagnóstico | "Enviar diagnóstico". |
| Field power saver | Poupança de energia no terreno | |
| Save photos on | Guardar fotografias em | |
| Appearance / Theme | Aspeto / Tema | |

## Photography terms

| English | pt-PT | Note |
|---|---|---|
| shutter / shutter button | obturador / disparador | |
| exposure / Expo tab | exposição / Expos. | |
| exposure compensation | compensação de exposição | |
| EV, ISO, AE, AF, WB, RAW, DNG, HEIC, HDR | as English | "Bloqueio AE/AF" as Apple. |
| white balance | equilíbrio de brancos | |
| focus / to focus / autofocus | foco / focar / focagem automática | "Nitidez" for the focus score readout. |
| Peaking | Peaking | |
| zoom / loupe / grid | zoom / lupa / grelha | |
| live picture | imagem ao vivo | |
| Bright view | Vista clara | ⚑ |
| Enhanced / Original | Melhorado / Original | |
| dark frames | imagens escuras (dark frames) | ⚑ |
| star trails | rastos de estrelas | |
| haze | neblina | ⚑ |
| Steady | Estável | "À espera de estabilizar…". ⚑ |
| timer | temporizador | |
| frame (one image of a sequence) | imagem | |
| photo | fotografia | |
| stop (EV step) | ponto | |
| caption | legenda | |

## Actions and states

| English | pt-PT |
|---|---|
| tap / double-tap / press and hold / swipe / pinch | tocar / tocar duas vezes / manter premido / deslizar / afastar ou juntar os dedos |
| Save / Saved | Guardar / Guardado(a) |
| Delete | Apagar |
| Cancel / Done / OK | Cancelar / OK / OK |
| Turn on / off; On / Off | Ligar / Desligar; Ligado / Desl. |
| Lock / Unlock | Bloquear / Desbloquear |
| Pin / Unpin | Fixar / Desafixar |
| Load | Carregar |
| Send / Share | Enviar / Partilhar |
| Flag / Reject / Compare | Assinalar / Rejeitar / Comparar |
| Allow | Permitir |
| Connected / Disconnected | Ligado / Desligado |
| waiting to send | à espera de envio |

## What stays English

Logs, diagnostics and the log viewer (for support), proper nouns, other apps' menu names in the assistant setup steps, units and abbreviations. On iPhone, iPad and Mac the About release notes are English in every language (as for Czech).
