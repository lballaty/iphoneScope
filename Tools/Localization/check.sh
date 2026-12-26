#!/bin/zsh
# File: Tools/Localization/check.sh
# Description: The translatability check (Build 7 step 1; Mac only, no simulator). Fails when
#              1. an on-screen text is not translatable (check-shown-text.py, which first proves itself on samples), or
#              2. the committed string catalogs are out of date with the code: a text is missing from the catalog,
#                 a text is no longer in the code, or a plural or comment changed (run update-catalog.sh, commit).
#              Then reports the catalogs (stale entries, languages, App Intents / Siri texts left as they are).
#              The export rewrites the catalogs; this check puts them back byte for byte afterwards.
#              --release: also fails while any language has entries needing review or not translated (machine
#              drafts are "needs_review" until a native speaker has checked them; the lead decides when one ships).
#              3. Czech is missing, unreviewed, still English, or has other placeholders or plural forms than
#                 the English (check-czech.py; operator 2026-12-25).
#              4. German or Portuguese (Portugal) is missing, still English, or has other placeholders or plural forms
#                 (check-translation.py; drafts awaiting native review only warn).
#              Usage: Tools/Localization/check.sh [--release]   (exit 0 = PASS)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
# Created: 2026-12-15
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-parity): Czech parity check
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt): German and Portuguese parity
HERE="${0:A:h}"
ROOT="${HERE:h:h}"
rc=0
echo "== on-screen text is translatable"
python3 -I "$HERE/check-shown-text.py" "$ROOT" || rc=1

echo "== string catalogs up to date with the code"
OUT="$(mktemp -d /tmp/l10n-check-XXXXXX)"
cats=(Localizable InfoPlist)
for c in $cats; do
  python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$ROOT/DigiScope/$c.xcstrings" "$OUT/$c.committed.xcstrings"
done
restore() {
  for c in $cats; do
    python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$OUT/$c.committed.xcstrings" "$ROOT/DigiScope/$c.xcstrings"
  done
}
trap restore EXIT INT TERM
if xcodebuild -exportLocalizations -project "$ROOT/DigiScope.xcodeproj" -localizationPath "$OUT/export" -exportLanguage en \
     -sdk iphoneos > "$OUT/export.log" 2>&1; then
  python3 -I "$HERE/catalog.py" tidy "$ROOT/DigiScope/Localizable.xcstrings" "$ROOT/DigiScope/InfoPlist.xcstrings" > /dev/null
  for c in $cats; do
    python3 -I -c 'import shutil,sys; shutil.copyfile(sys.argv[1], sys.argv[2])' "$ROOT/DigiScope/$c.xcstrings" "$OUT/$c.fresh.xcstrings"
    if python3 -I "$HERE/catalog.py" compare "$OUT/$c.committed.xcstrings" "$OUT/$c.fresh.xcstrings"; then
      echo "PASS $c.xcstrings matches the code"
    else
      echo "FAIL $c.xcstrings is out of date: run Tools/Localization/update-catalog.sh and commit it"
      rc=1
    fi
  done
else
  tail -20 "$OUT/export.log"; echo "FAIL export did not run ($OUT/export.log)"; rc=1
fi
restore
trap - EXIT INT TERM

echo "== Czech parity (every text has reviewed Czech; Tools/Localization/check-czech.py)"
python3 -I "$HERE/check-czech.py" "$ROOT" || rc=1

echo "== German and Portuguese (Portugal) parity (drafts complete; native review pending is a warning; check-translation.py)"
python3 -I "$HERE/check-translation.py" de "$ROOT" || rc=1
python3 -I "$HERE/check-translation.py" pt-PT "$ROOT" || rc=1

echo "== catalog report${1:+ ($1)}"
python3 -I "$HERE/catalog.py" report "$ROOT/DigiScope/Localizable.xcstrings" "$ROOT/DigiScope/InfoPlist.xcstrings" ${1:-} || rc=1
[[ $rc -eq 0 ]] && echo "TRANSLATABILITY CHECK: PASS" || echo "TRANSLATABILITY CHECK: FAIL"
exit $rc
