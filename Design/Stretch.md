# Stretch for faint star stacks (E8)

**File:** Design/Stretch.md
**Description:** A "Stretch" adjustment in Review for Stack, long stack / Long exposure and star-trail photos: black point, midtones, white point, an Auto button that sets them from the histogram, and optional background flattening (subtracting a heavily blurred copy). Saved as a new photo; the original is never changed. Maths in `DigiScope/Review/StretchMath.swift` and `android/app/src/main/java/com/searchingfool/justscope/StretchMath.kt` (same numbers); Mac check `Tools/ReviewMeasurements/StretchCheck`, Android JVM test `StretchMathTest`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)

## Where it is

Review → a photo whose setup record says Stack, LongStack or StarTrails → **Stretch** ("Roztáhnout"; Android's menu item "Stretch…", "Roztáhnout jas…"): on the iPhone, iPad and Mac a "Stretch" button with a wand in the photo's bottom bar (the top bar has no room at 320 pt), on Android in the photo's ⋯ menu (no room in its top bar at 320 dp). The screen opens with Auto applied. The screen: the preview (fits 320 × 693 pt above the controls; beside them on an iPad, a Mac window or an Android tablet), the source line ("Source: 16-bit TIFF" or "Source: the photo, 8-bit"), the sliders, **Auto**, **Reset** and **Save as copy** ("Uložit jako kopii"). Photos without such a setup record (single photos, photos taken elsewhere) do not show the button: a stretch is for linear-looking stacked sky, and keeping the button off ordinary photos keeps the top bar short at 320 pt.

## The maths (applied to every channel with the same numbers, so colours keep their ratios)

Values are the samples scaled to 0…1, tone-curve encoded (on the iPhone the picture's sRGB tone-curve values, which for a Display P3 photo differ from the file's own samples only in the primaries): 8 bits from the photo, 16 bits from the Stack's TIFF. A linear-light source (a TIFF with a linear colour space) is stretched as linear.

1. **Background flattening** (amount a, 0…1, default 0 = off). A background map is made from the picture: averaged down to a grid of 64 cells on the long side, a 3 × 3 median twice (stars and small bright objects removed), then a 5 × 5 box blur twice (≈ a Gaussian of σ 2 cells, about 1/32 of the picture). The map is enlarged bilinearly and `x' = max(0, x − a · (bg − median(bg)))`: the gradient is taken out and the average sky level stays, so the black point still means the same.
2. **Black and white point** b (0…0.5) and w (b + 0.01…1): `n = clamp((x' − b) / (w − b), 0, 1)`.
3. **Midtones** m (0.001…0.999, 0.5 = unchanged), the midtones transfer function used in astronomy software (PixInsight's screen transfer function, Siril's autostretch): `MTF(m, n) = (m − 1) n / ((2m − 1) n − m)`, so MTF(m, 0) = 0, MTF(m, m) = 0.5, MTF(m, 1) = 1, MTF(0.5, n) = n. A smaller m brightens the faint part.

**Auto** (from the histogram): a 4096-bin histogram of the luminance (0.2126 R + 0.7152 G + 0.0722 B) of a copy at most 1024 px on the long side, after flattening when it is on. med = its median, MADn = 1.4826 × median |x − med|. b = clamp(med − 2.8 · MADn, 0, 0.5); w = 1; m = MTF(0.25, (med − b) / (w − b)), clamped to 0.001…0.999. The sky ends at 0.25 of full brightness (the usual target background), the noise floor just above black. When MADn is 0 (a flat picture), b = 0 and m from the median alone.

The curve is applied as a 4096-entry table (Core Image `CIColorCurves` in the file's own colour space on the iPhone; a float table on Android), checked against the formula within 1/1000.

## The source and the saved copy

- **Source:** the Stack's 16-bit TIFF when it has one (E7, saved with "RAW (DNG) too" on: its own Photos item `<photo name>_16bit` on the iPhone, found among the photos made within 10 minutes of the stack; `<name>_16bit.tif` beside the JPEG on Android; a TIFF resource of the same asset or a same-name `.tif` is accepted too). Both platforms write that TIFF tone-curve encoded (iPhone: Display P3 after the picture adjustments; Android: sRGB from the linear sums), so the stretch treats its samples as encoded, like the photo's, only with 16 bits. Otherwise the photo itself (original version, not an edited one).
- **Saved:** a new photo in the library (iPhone: a new Photos asset, HEIC, `<name>-stretch.heic`, added to the original's justScope albums, 10-bit when the source was the 16-bit TIFF (measured on the Mac: ImageIO writes 10 bits from 16-bit pixels), 8-bit otherwise; Android: a new JPEG, quality 95, in the same folder, `<name>-stretch.jpg`; a TIFF source is stretched in 16 bits and rounded once). In test mode the iPhone records the copy's id like every saved photo, so a device test can delete exactly it. The original photo's metadata is copied (setup record, caption, location, camera data; orientation 1, pixel size of the copy), and the setup record gains `stretch` = "b 0.031 m 0.087 w 1 flat 0.5". The original is never touched; the new copy is selected in Review afterwards.

## Logging (always on, `review: stretch …`)

- `stretch open <ref>: source <16-bit TIFF|photo 8-bit> <w>x<h>, mode <mode>`
- `stretch auto <ref>: median <x> MADn <x> -> black <b> mid <m> white <w>`
- `stretch save <ref>: <params>, new photo <ref>, <type> <bytes> bytes, <ms> ms`; and the check `stretch save check: original unchanged (<bytes> bytes, same modification date) and the copy reads back <w>x<h>` (FAIL at error level otherwise).
- Every failure with the system's error and the parameters.

## Platform differences

- Android's histogram bins are centred at i/4095, the iPhone's at (i + 0.5)/4096: Auto's numbers differ by at most 1/4096; both reach the 0.25 target in their tests.
- Android saves an 8-bit JPEG copy beside the original file; the iPhone saves a HEIC Photos asset (see above).

## Decisions for the operator to review

1. **A new photo, not an edit.** The other Review edits are reversible PhotoKit edits of the same photo; a stretch is a different picture you will want beside the original, so it is saved as a new one (as the task asked).
2. **Linked channels.** One curve for R, G and B keeps star colours; per-channel stretch (which neutralises a coloured sky) can be added later.
3. **Encoded values when there is no TIFF.** An 8-bit HEIC/JPEG has already been tone-mapped; stretching it works but bands sooner than the 16-bit TIFF. The source line says which one is used.
4. **Background flattening off by default.** It also removes large faint objects (a nebula filling the frame); the slider is there when a light-polluted gradient needs it.

## Tests

- Mac `Tools/ReviewMeasurements/StretchCheck` (29 gates): MTF identities and monotonicity; black/white mapping; Auto on a synthetic sky (median 0.05, noise 0.005) puts the median at 0.2509; flattening removes 99.4 % of a linear gradient (inner bands; 99 % at the outer tenths) and keeps a star's height within 0.2 %; the Core Image pipeline matches the formula (linear with flattening: mean error 0.0001, max 0.0003; 8-bit sRGB: max 0.0019); the saved copy is an upright HEIC that keeps the setup record and adds `stretch`; the original file is byte for byte unchanged.
- Simulator `DigiScopeUITests/ReviewModuleTests` `testZZStretchFitsAndSavesACopy` and `testZZStretchFitsInCzech` (run with `REVIEW_UI_ONLY=… Tools/ReviewMeasurements/review-ui-simulator.sh`): every control inside 320 × 693 pt in English and Czech, Auto applied on open, Save as copy adds one photo.
- Android JVM `StretchMathTest`: the same numbers.
- Android layout at 320 dp: short texts that shrink to fit; not yet measured in the emulator layout matrix.
