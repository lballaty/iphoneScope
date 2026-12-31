# Merge exposures and Merge bracket

**File:** /Design/Merge-Exposures.md (in the justScope repository)
**Description:** Merge exposures (release plan E3): one photo with the highlight and shadow detail of several exposures,
from Review (2–5 photos chosen by hand) and, since build 13, straight after an exposure bracket ("Merge bracket"). The
method, why the first version's method was kept, what is saved, logging, checks, and decisions for the operator.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3)

## What it does

- **Review** (from `feat/mergeexposures`, 2026-12-26, now on build 13, still marked experimental): tick 2–5 photos of the
  same scene, tap Merge in the select bar; the reference beside the merged picture; Save makes a new photo. iPhone, iPad
  and Mac. Details: `Design/Development-Plan.md` → "Merge Exposures", `Design/Review-Select-And-Filter.md`.
- **Merge bracket** (build 13): Shoot → More… (Single), with Bracket on 3 or 5 photos, the **Merge** switch on the Step row
  (off by default). After each bracket, its photos are saved as before, then one more photo merged from them. The bracket's
  photos are always kept. Both phones (Android: `android/PARITY.md`).

## Method (kept from the first version)

1. **Reference:** the photo of middle brightness; in a bracket that is the metered (0 EV) photo, #1.
2. **Alignment of small shifts:** on a 2048 px grey copy with each photo's brightness equalised (histogram), a whole-frame
   phase correlation for the coarse shift, then up to 140 tiles with real detail correlated and a shift + rotation + scale
   fitted to the tiles that agree (weighted least squares). Refused when too few tiles agree or the framing changed too
   much (over 5°, ±7 % zoom, 20 % shift).
3. **Shared crop** of the area every aligned photo covers (refused below 60 %).
4. **Ghosts:** where a photo's local pattern disagrees with the reference's after brightness matching (windowed
   correlation), it is left out there, so a moving bird or branch comes from the reference alone; refused above 30 % moved.
5. **Blend:** exposure fusion (Mertens, Kautz and Van Reeth, "Exposure Fusion", Pacific Graphics 2007): each pixel's
   weight is (local contrast + 0.05) × (saturation + 0.05) × well-exposedness (Gaussian around mid-grey, σ 0.2, per
   channel), the photos blended in a Laplacian pyramid weighted by the Gaussian pyramid of the weights, so there are no
   seams. One photo is resident at a time (running sums).
6. **Save:** the reference's metadata, upright, SDR, HEIC when the reference is HEIC.

**Decision: keep the method, do not replace it** (worker decision for the operator's review). Reasons:
- Exposure fusion needs no camera response curve and no exposure times, so it works on the processed HEIC/JPEG photos the
  phones give and on photos without metadata; an HDR radiance merge plus tone mapping (Debevec–Malik, then a local
  operator) needs linear data or a fitted response, and a tone mapper of its own, for no gain in an SDR photo.
- It is the published method behind OpenCV's `MergeMertens` and most phone "HDR" before multi-frame raw pipelines; its
  known weakness (halos beside strong edges when the weights' blur crosses them) is now measured by a gate and stays far
  under the limit (below).
- The alignment is stronger than the bracket needs (it was built for hand-held, hand-picked photos), and the motion mask
  is what keeps a bracket of a live subject usable. A faster translation-only path (Ward's MTB) was considered for the
  bracket and not used on iPhone: a scope mount can still turn slightly between photos taken a second apart, and the
  tile fit measures that at little cost (Mac: plan about 0.2 s for 3 × 2 MP). Android uses MTB (translation only) in a
  pure-Kotlin port; the difference is recorded in `android/PARITY.md`.

One defect found and fixed while joining it to the bracket: a reference that already has a caption (every justScope photo,
whose setup record writes one) made ImageIO fail the whole encode when the caption was set again, so a merge whose
reference was a justScope photo returned nothing. The old caption is now removed first (`ExposureMerge.encode`).

## The merged bracket photo

- **Setup record** (`Design/Setup-Metadata-In-Photos.md`, schema 1, fields added only): the metered photo's record with
  `mode` **MergedBracket**, the bracket's `bracketId` and `bracketCount`, no `bracketIndex`/`bracketEV` of its own (the
  reference's are removed). Caption: "justScope · Merged bracket of 3 (B1A2B3C4D) · 1/500 s ISO 50 · zoom 1.0× · …".
- **Its source photos:** `mergeSources` lists each bracket photo by the bracket id, its place and EV, and its name in
  Photos: "B1A2B3C4D #1 0 EV 2026-12-31_0012, B1A2B3C4D #2 -1 EV 2026-12-31_0013, …"; `mergeReference` names #1. Also
  `mergeMethod` (ExposureFusion/1), `mergeSourceCount`, `mergeAlignment` (per photo), `mergeCrop`, `mergeMoving`,
  `mergeMillis` (time), `mergePeakMB` (memory), `mergeLongSide` when merged smaller.
- Its own name (PhotoNamePattern, mode MergedBracket) and the reference's place and direction.

## When it runs, time and memory

- After the bracket's saves, in the same save queue (so it never delays the bracket's photos and the next press queues
  behind it), off the main thread at utility priority. The shutter is free during the merge.
- **Memory guard:** about 76 MB per merged megapixel (Mac check: +590 MB plan, +320 MB blend for 12 MP). Merged at full
  size when the memory free (`os_proc_available_memory`) is at least 1.5 × the estimate, else at a 3000 px, then 2000 px
  long side; below that not made ("too little memory"). Logged either way.
- **Logged** ([MERGE_BRACKET], always on): start (photos, size, estimate, memory free), every alignment and motion line,
  and one verdict: "merged bracket B…: 3 photos -> 3990x2990 in 2140 ms (plan 310, blend 1830), memory peak +410 MB,
  available 1200 -> 900 MB", or refused with its reason, or FAILED. The saved line names the sources by place and EV
  (never the photo names: they can hold the typed session name).
- On screen: "Saved merged photo", or "Merged photo not made: <the reason in words>".

## Checks

- **Mac:** `Tools/MergeExposures/MergeExposuresCheck` (in `run-mac-checks.sh`), synthetic −2/0/+2 EV brackets (8 stops of
  light, a clipped textured disc, a deep shadow patch): alignment within 0.5 px; highlight 99.7 % → 0.8 % clipped with its
  texture back (r 0.98); shadow detail r 0.33 → 0.67; whole frame 12.6 % → 0.1 % clipped; **no halos**: the band 6–22 px
  beside the bright disc and inside the shadow patch against a band further out, compared with the reference, −0.2 and
  +0.3 levels (limit ±8 levels of 255, about the size of a rim a person starts to see on a smooth area beside a bright
  window); motion 3.8 levels from the still merge (14.3 without the mask); refusals; 12 MP time and memory. **Merge
  bracket section:** the memory guard's steps, the record (mode, id, count, no place/EV), the source list, time and memory
  in the photo, the caption, a smaller merge when short of memory, a refusal for a bracket that does not line up.
- **Device:** `Tools/DeviceTests/focusbracket.sh` (part 3): a 3-photo bracket with Merge on; merged photo saved with its
  time and memory, or the refusal said. First run, iPhone 12, 2026-12-31 00:38 UTC, in a dark room: the bracket's 3
  photos saved (1/14 s at ISO 5000, 2500, 5000: the +1 EV photo limited by the camera's range), the merge refused in
  583 ms ("photo 2 has too little detail to line up": frame brightness 0.011, 94 % black), 2036 MB free, nothing else
  lost. A merge's time and memory on a real 12 MP bracket in light is still to be measured.

## Decisions for the operator to review

1. **Off by default**, a switch on the Step row (the More… card gains no row).
2. **The merged photo is SDR** (as the Review merge): no HDR gain map; the bracket's own photos keep theirs.
3. **Reference = the metered photo** (its framing, time, place and metadata).
4. **Merge after saving, not instead of saving:** a refused or failed merge never loses a bracket photo.
5. **Still "experimental"** in Review's name and in the merged photo's software tag until the comparison on real scope
   brackets (haze, shimmer) is done; Merge bracket's switch says "Merge" without the word to fit 320 pt.
6. **Later:** grouping a bracket and its merged photo in Review; merging a focus bracket (focus stacking,
   `Design/Focus-Bracketing.md`).
