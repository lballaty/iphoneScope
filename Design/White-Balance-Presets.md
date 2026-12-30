# White-balance presets

**File:** Design/White-Balance-Presets.md
**Description:** Plan J7 (research R7): Auto, Daylight, Cloudy, Shade, Tungsten and Fluorescent beside the Temp (kelvin) control on the iPhone, iPad and Mac remote, Android and the browser remote. What a preset is, the kelvin table and its source, how each platform asks the camera for it, memory per mode and in configurations, logging and checks.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7)

## 1. What the person sees

- **iPhone / iPad / Mac (camera phone and remotes, the same panel):** Colour → More… → first row **Light** with a menu: Auto, Daylight · 5500 K, Cloudy · 6500 K, Shade · 7500 K, Tungsten · 2850 K, Fluorescent · 3800 K. The row shows the preset in use, or "Custom" (Temp or Tint moved by hand), or "Lock". The Temp and Tint sliders follow the preset.
- **Android:** Colour tab, white balance view: under Auto / Lock / Manual a button **Light: Daylight ▾** opens the same list. Only the presets this camera can take are listed; the button is hidden when it can take none but Auto.
- **Browser remote (Android):** Colour → white balance: a **Light** drop-down with the same list (the phone sends which ones its camera takes).
- Czech: **Světlo**: Auto, Denní světlo, Zataženo, Stín, Žárovka, Zářivka; "Vlastní" for Custom.

Decision (worker, for the operator's review): the label is **Light** ("Světlo"), not "Preset", because "Presets / Předvolby" already means the shutter hold's list of configurations (Design/Czech-Glossary.md). A menu, not six segments, because six names do not fit 320 pt in Czech ("Denní světlo").

## 2. The kelvin table

| Preset | Kelvin | Tint | Android AWB mode |
|---|---|---|---|
| Auto | measured | measured | `CONTROL_AWB_MODE_AUTO` |
| Daylight | 5500 | 0 | `DAYLIGHT` |
| Cloudy | 6500 | 0 | `CLOUDY_DAYLIGHT` |
| Shade | 7500 | 0 | `SHADE` |
| Tungsten | 2850 | 0 | `INCANDESCENT` |
| Fluorescent | 3800 | 0 | `FLUORESCENT` |

Source: Adobe Camera Raw / Lightroom white-balance presets (Daylight 5500 K, Cloudy 6500 K, Shade 7500 K, Tungsten 2850 K = CIE illuminant A at 2856 K, Fluorescent 3800 K), the table most photographers know from editing. Camera makers' own presets differ a little (for example Tungsten 3200 K, Fluorescent 4000 K on many cameras); Adobe's were chosen because they are published and fixed. Adobe's tints (+10, +21) are on Adobe's own scale, not the camera's, so presets set tint 0.

Android's own preset modes are tuned by the phone maker. The Camera2 reference names Daylight as D65 (about 6500 K) and Incandescent as illuminant A, so on Android the picture with a preset follows the phone's tuning; the Temp readout shows the table's value.

## 3. How a preset is stored: not at all

A preset is read back from the white balance the app already saves: **Auto** = auto white balance; any other preset = **Manual at its kelvin with tint 0**. Choosing Daylight sends exactly what moving Temp to 5500 K and Tint to 0 sends (iPhone: `setWhiteBalance(temperature: 5500, tint: 0)`; Android: `wbManual = true, wbKelvin = 5500, wbTint = 0`). Consequences:

- **Per mode:** Scope and No scope keep their own camera settings (ScopeModeSettings), so each keeps its own preset; No scope starts from the Photo default, which is Auto.
- **Configurations:** they already save white-balance mode, Temp and Tint; a configuration saved with Tungsten loads as Tungsten. No format change, nothing to migrate.
- **Old settings and configurations:** read as they always were; one saved at exactly 5500 K, tint 0 shows as Daylight (it is Daylight).
- **Remotes:** the iPhone/iPad/Mac remote shares the panel and sends the same command. The browser remote sends one `wbPreset` command (so mode, Temp and Tint change together) and reads `wb.preset` / `wb.presets` from the state; a phone without J7 sends no list and the row stays hidden.
- Moving Temp or Tint off the value is "Custom" at once.

## 4. Asking the camera

- **iPhone:** the existing Manual path: `deviceWhiteBalanceGains(for: temperatureAndTintValues)`, each gain limited to 1 … `maxWhiteBalanceGain` (WhiteBalanceGainLimits; an out-of-range gain raises an exception AVFoundation cannot recover from), then `setWhiteBalanceModeLocked(with:)`. A camera without custom gains (the virtual Dual Wide in No scope) stays on auto with the setting kept, as before ([WB_CUSTOM_UNSUPPORTED]).
- **Android:** `WbPreset.path`: a preset the camera lists in `CONTROL_AWB_AVAILABLE_MODES` uses that mode (the phone's own tuning for that light, no matrix guesswork); otherwise the Temp/Tint gains with `CONTROL_AWB_MODE_OFF`, where the camera has manual post-processing; otherwise auto. So phones without manual white balance (common on Samsung) now get the presets their camera lists. The clamp that drops Manual on such phones keeps a preset the camera has a mode for.
- **Battery:** nothing per frame. The request is built when settings change; a preset is one request.

## 5. Logging (always on)

- iPhone: `white balance preset daylight 5500 K tint 0 gains asked R/G/B given R/G/B (<camera name>, max gain <n>) [WB_PRESET]` (format; gains to 3 decimals), each time a preset is chosen; once when Temp/Tint leave a preset ("preset custom …"); "white balance preset auto (was Manual)" when Auto is chosen.
- Android: `wb.preset_chosen` (preset, kelvin, source: camera phone / browser remote) and `wb.preset` whenever what the camera is asked changes (preset or custom / lock, kelvin, tint, path `preset_mode` / `gains` / `auto`, `awbMode`, gains).

## 6. Checks

- Mac: `Tools/WhiteBalance/WhiteBalancePresetCheck` (in run-mac-checks.sh): the table, read-back, Custom after a slider move, Lock no preset, settings stored before presets, Scope / No scope own presets, a preset's gain above the camera's maximum clamped, the log line.
- Android JVM: `WhiteBalancePresetTest` (9): the same table as the iPhone, choose and read back, Custom, path (own mode → gains → auto), offered per camera, old settings, each mode its own preset (through ScopeModeSettings), the browser command, log fields.
- Layout: Android `AND-WB-PRESET-MENU`, `AND-WB-PRESET-TUNGSTEN` (layout_matrix.py); the iPhone's `<p>-TAB-COLOUR-MORE` covers the Light row in the More… card; browser `WEB-TAB-COLOUR`.
- Device (pending at the time of writing): choose each preset on the iPhone 13 and read the [WB_PRESET] gains; on Android, confirm which presets a Pixel and the Galaxy S21 FE list.
