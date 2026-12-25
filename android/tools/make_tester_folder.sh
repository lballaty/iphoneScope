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
# Usage: android/tools/make_tester_folder.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ANDROID="$(cd "$HERE/.." && pwd)"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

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
