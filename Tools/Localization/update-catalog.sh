#!/bin/zsh
# File: Tools/Localization/update-catalog.sh
# Description: Brings the app's string catalogs (DigiScope/Localizable.xcstrings, DigiScope/InfoPlist.xcstrings) up to
#              date with the code: Xcode's export finds every translatable text (literals in views, String(localized:),
#              LocalizedStringResource) and adds new ones and marks removed ones stale; catalog.py tidy then adds the
#              English plural forms, marks texts without words as not to translate, and drops stale untranslated
#              entries. Run it after changing on-screen text, then commit the catalogs (check.sh fails until then).
#              Usage: Tools/Localization/update-catalog.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
# Created: 2026-12-15
HERE="${0:A:h}"
ROOT="${HERE:h:h}"
OUT="$(mktemp -d /tmp/l10n-export-XXXXXX)"
xcodebuild -exportLocalizations -project "$ROOT/DigiScope.xcodeproj" -localizationPath "$OUT" -exportLanguage en \
  -sdk iphoneos > "$OUT/export.log" 2>&1 || { tail -20 "$OUT/export.log"; echo "STOP: export failed ($OUT/export.log)"; exit 2; }
python3 -I "$HERE/catalog.py" tidy "$ROOT/DigiScope/Localizable.xcstrings" "$ROOT/DigiScope/InfoPlist.xcstrings" || exit 2
python3 -I "$HERE/catalog.py" report "$ROOT/DigiScope/Localizable.xcstrings" "$ROOT/DigiScope/InfoPlist.xcstrings"
echo "export: $OUT"
