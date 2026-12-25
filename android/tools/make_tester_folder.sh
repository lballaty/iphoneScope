#!/bin/bash
# File: android/tools/make_tester_folder.sh
# Description: Makes the folder the operator sends to the Android tester (controller 2026-12-24 21:39, operator
#              option a): builds the release APK signed with the permanent tester key, and puts into a NEW folder
#              ~/Downloads/justScope-android-<version>-<YYYY-MM-DD>/ the APK (named with the version), the manual in
#              Czech and English as HTML (opens in any browser, e.g. on Windows 11) and as PDF (printed by headless
#              Chrome), and short install steps in both languages. Never overwrites: refuses if the folder exists.
#              Sends nothing anywhere.
#              Google Play takes an App Bundle, not this APK: `./gradlew bundleRelease` in android/ makes
#              app/build/outputs/bundle/release/app-release.aab, signed with the same key (android-play, 2026-12-25);
#              it is deliberately not put in the tester folder.
#              Pre-handover rule (Design/Development-Plan.md, operator 2026-12-25): refuses unless the Android layout
#              matrix (android/tools/layout_matrix.py) PASSED, complete, for this very commit with no uncommitted
#              Android source changes. --skip-layout-matrix "<reason>" overrides it; the reason, who and when are
#              written into the folder (Layout-matrix.txt), as is the PASS record otherwise.
# Usage: android/tools/make_tester_folder.sh [--skip-layout-matrix "<reason>"]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
#               layout-matrix): the layout matrix gate and --skip-layout-matrix

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ANDROID="$(cd "$HERE/.." && pwd)"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

SKIP_LM=""
while [ $# -gt 0 ]; do
  case "$1" in
    --skip-layout-matrix)
      SKIP_LM="${2:-}"
      if [ -z "$SKIP_LM" ]; then
        echo "BLOCKED: --skip-layout-matrix needs a reason in quotes, e.g. --skip-layout-matrix \"emulator broken, operator ok 14:05\"" >&2
        exit 1
      fi
      shift 2 ;;
    *) echo "unknown option: $1 (usage: make_tester_folder.sh [--skip-layout-matrix \"<reason>\"])" >&2; exit 2 ;;
  esac
done

# Layout matrix gate: the newest run for this commit must have PASSED the complete matrix on unchanged sources.
COMMIT="$(git -C "$ANDROID" rev-parse HEAD)"
LM="$ANDROID/build/layout-matrix/latest-$COMMIT.json"
if [ -z "$SKIP_LM" ]; then
  if [ -n "$(git -C "$ANDROID" status --porcelain -- app build.gradle.kts settings.gradle.kts)" ]; then
    echo "BLOCKED: uncommitted Android source changes: the layout matrix result cannot vouch for them. Commit, run" >&2
    echo "         android/tools/layout_matrix.py on the emulator, then make the folder." >&2
    exit 1
  fi
  if [ ! -f "$LM" ]; then
    echo "BLOCKED: no layout matrix run for commit ${COMMIT:0:12}. Run android/tools/layout_matrix.py on the emulator" >&2
    echo "         (about 40 minutes), or pass --skip-layout-matrix \"<reason>\" (the reason goes into the folder)." >&2
    exit 1
  fi
  if ! python3 -I - "$LM" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
problems = []
if m.get("result") != "PASS":
    problems.append(f"result {m.get('result')} ({m.get('counts', {}).get('FAIL')} FAIL)")
if not m.get("complete"):
    problems.append("partial run (--only, --forms or --langs, or interrupted)")
if m.get("tree_dirty"):
    problems.append("it was run with uncommitted Android source changes")
if problems:
    print("BLOCKED: the layout matrix for this commit did not pass: " + "; ".join(problems) + f". Report: {m.get('report')}", file=sys.stderr)
    sys.exit(1)
PY
  then
    exit 1
  fi
fi

if [ ! -f "$HOME/.android/justscope-signing.properties" ]; then
  echo "BLOCKED: no tester signing key (~/.android/justscope-signing.properties); a debug build would not install over earlier versions." >&2
  exit 1
fi

VERSION="$(grep -E 'versionName *= *"' "$ANDROID/app/build.gradle.kts" | sed -E 's/.*"([^"]+)".*/\1/')"
DAY="$(date +%Y-%m-%d)"
OUT="$HOME/Downloads/justScope-android-$VERSION-$DAY"
if [ -e "$OUT" ]; then
  echo "BLOCKED: $OUT already exists; nothing overwritten. Move or rename it first, or bump the version." >&2
  exit 1
fi

echo "Building release ${VERSION}…"   # braces: without them bash (set -u) read "…" as part of the name
"$ANDROID/gradlew" -q -p "$ANDROID" testDebugUnitTest assembleRelease
APK="$ANDROID/app/build/outputs/apk/release/app-release.apk"
BT="$(ls -d "$HOME/Library/Android/sdk/build-tools/"* | sort -V | tail -1)"
"$BT/apksigner" verify "$APK"

mkdir "$OUT"
# The layout matrix record goes with the build (no local paths: the folder leaves this Mac).
if [ -n "$SKIP_LM" ]; then
  printf 'Layout matrix: SKIPPED\nReason: %s\nBy: %s on %s\nCommit: %s\n' "$SKIP_LM" "$(id -un)" \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$COMMIT" > "$OUT/Layout-matrix.txt"
  echo "WARNING: layout matrix skipped: $SKIP_LM (recorded in $OUT/Layout-matrix.txt)" >&2
else
  python3 -I - "$LM" > "$OUT/Layout-matrix.txt" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
print(f"Layout matrix: {m['result']} ({m['counts']['FAIL']} FAIL, {m['counts']['WARN']} WARN in {m['screens']} screens)")
print(f"Commit: {m['commit']}\nApp: {m.get('app_version')}\nFinished: {m['finished']}\nForms: {', '.join(m['forms'])}; languages: {', '.join(m['langs'])}")
PY
fi
cp -n "$APK" "$OUT/justScope-android-$VERSION.apk"
cp -n "$ANDROID/app/src/main/assets/manual/manual-cs.html" "$OUT/Navod-cs.html"
cp -n "$ANDROID/app/src/main/assets/manual/manual-en.html" "$OUT/Manual-en.html"
sed "s/VERZE/$VERSION/" "$HERE/tester-install-cs.txt" > "$OUT/Instalace-cs.txt"
sed "s/VERSION/$VERSION/" "$HERE/tester-install-en.txt" > "$OUT/Install-en.txt"

# PDFs: printed with both phones' parts shown (the HTML's print style is black on white).
for pair in "cs:Navod-cs" "en:Manual-en"; do
  lang="${pair%%:*}"; name="${pair##*:}"
  "$CHROME" --headless=new --disable-gpu --no-pdf-header-footer --print-to-pdf="$OUT/$name.pdf" \
    "file://$ANDROID/app/src/main/assets/manual/manual-$lang.html?p=both" >/dev/null 2>&1
  test -s "$OUT/$name.pdf" || { echo "PDF not made: $name" >&2; exit 1; }
done

echo "Done: $OUT"
ls -la "$OUT"
