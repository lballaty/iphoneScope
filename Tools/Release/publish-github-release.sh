#!/bin/zsh
# File: Tools/Release/publish-github-release.sh
# Description: Puts a tested justScope build into the public releases repo SearchingFool/justScope (operator
#              2026-12-26: "let's put that process into our pipeline now - make also the macos, ios builds available
#              too"; shared with searchingfool-publishing, who own the public wording). Creates a DRAFT release, or adds
#              files to an existing draft; it is published only with --publish, which the operator says go for each
#              time. Never replaces a file already in a release. These are BETA releases (operator 2026-12-26: "beta
#              releases at this time not production"): titles say beta; production goes through the stores. They are not
#              flagged "pre-release" on GitHub, because .../releases/latest/download/... skips pre-releases.
#
#              android <tester folder>   the folder made by android/tools/make_tester_folder.sh. Checks: the folder's
#                                        Layout-matrix.txt says PASS; the APK is signed with the permanent tester key
#                                        (certificate SHA-256 below). Files: justScope-android.apk (one fixed name, so
#                                        .../releases/latest/download/justScope-android.apk always gives the newest),
#                                        Navod-cs.pdf, Manual-en.pdf. Tag v<versionName>, e.g. v0.3.0-android.
#                                        Android releases are marked "latest".
#              mac <DigiScope.app>       a Mac Catalyst app exported with Developer ID and notarized. Checks: signed
#                                        by "Developer ID Application", accepted by Gatekeeper, notarization ticket
#                                        stapled. Files: justScope-mac.zip (fixed name, for .../latest/download/) and
#                                        justScope-mac-<version>-<build>.zip. Tag v<version>-build<N> (shared with the
#                                        iPhone/iPad entry of the same build). Marked latest.
#              Whichever release becomes latest also carries the other platform's current fixed-name file, so both
#              fixed links keep working (searchingfool-publishing 2026-12-26, option a).
#              ios <version> <build> --testflight <url>
#                                        no file: Apple allows no iPhone app download. Adds the TestFlight link to the
#                                        v<version>-build<N> release notes. Never marked latest.
#
#              Options: --notes <file> (release notes; publishing's wording; without it a factual placeholder is
#              written and the release stays a draft), --publish (make the draft public), --dry-run (check and show,
#              change nothing).
#              Usage: zsh Tools/Release/publish-github-release.sh android ~/Downloads/justScope-android-0.3.0-android-2026-12-25
#                     zsh Tools/Release/publish-github-release.sh mac /tmp/justscope-mac-devid/DigiScope.app --notes notes.md
#                     zsh Tools/Release/publish-github-release.sh ios 1.1.0 9 --testflight https://testflight.apple.com/join/XXXX
#                     zsh Tools/Release/publish-github-release.sh android <folder> --publish
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
# Created: 2026-12-26
set -u
REPO=${JUSTSCOPE_RELEASE_REPO:-SearchingFool/justScope}   # override only to test against a throwaway repo
TESTER_CERT=9fee8b7bfa3d5dac3cc87bd5d4e021237c05aa95f53171d8bdbdc742a47a3dcd
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
die() { print -u2 "REFUSED: $*"; exit 1; }
say() { print "== $*"; }

platform=${1:-}; shift 2>/dev/null
NOTES=""; PUBLISH=0; DRY=0; TF=""; args=()
while (( $# )); do
  case $1 in
    --notes) NOTES=$2; shift 2 ;;
    --publish) PUBLISH=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --testflight) TF=$2; shift 2 ;;
    *) args+=($1); shift ;;
  esac
done
[[ -n $NOTES && ! -s $NOTES ]] && die "notes file $NOTES is missing or empty"
gh auth status >/dev/null 2>&1 || die "gh is not logged in (gh auth login)"
STAGE=$(mktemp -d /tmp/justscope-release-stage-XXXXXX)
files=(); latest=false

case $platform in
  android)
    dir=${args[1]:-}; [[ -d $dir ]] || die "android needs the tester folder made by make_tester_folder.sh"
    apk=($dir/justScope-android-*.apk(N)); (( ${#apk} == 1 )) || die "expected one justScope-android-<version>.apk in $dir"
    version=${${apk[1]:t}#justScope-android-}; version=${version%.apk}
    grep -q "^Layout matrix: PASS" $dir/Layout-matrix.txt 2>/dev/null || die "$dir/Layout-matrix.txt does not say PASS (pre-handover rule)"
    bt=$(ls -d ~/Library/Android/sdk/build-tools/* | tail -1)
    cert=$("$bt/apksigner" verify --print-certs ${apk[1]} 2>&1 | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)
    [[ $cert == $TESTER_CERT ]] || die "APK is signed with certificate '$cert', not the permanent tester key"
    say "APK $version, tester key OK, layout matrix PASS"
    ln -s ${apk[1]:A} $STAGE/justScope-android.apk
    files=($STAGE/justScope-android.apk)
    for f in Navod-cs.pdf Manual-en.pdf; do [[ -s $dir/$f ]] && files+=($dir/$f:A); done
    tag=v$version; title="justScope beta pro Android / for Android $version"; latest=true
    facts="Android $version. APK signed with the tester key (SHA-256 ${TESTER_CERT[1,16]}…). $(head -2 $dir/Layout-matrix.txt | tr '\n' ' ')"
    ;;
  mac)
    app=${args[1]:-}; [[ -d $app && -f $app/Contents/Info.plist ]] || die "mac needs the exported DigiScope.app"
    codesign -dvv $app 2>&1 | grep -q "^Authority=Developer ID Application" \
      || die "$app is not signed with Developer ID (export with method developer-id; see Tools/Release/README.md)"
    spctl -a -t exec -vv $app >/dev/null 2>&1 || die "Gatekeeper does not accept $app (not notarized?)"
    xcrun stapler validate $app >/dev/null 2>&1 || die "no stapled notarization ticket on $app (xcrun stapler staple)"
    version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" $app/Contents/Info.plist)
    build=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" $app/Contents/Info.plist)
    say "Mac app $version ($build): Developer ID, Gatekeeper OK, ticket stapled"
    ditto $app $STAGE/justScope.app || die "could not stage the app"
    ditto -c -k --keepParent $STAGE/justScope.app $STAGE/justScope-mac-$version-$build.zip || die "could not zip the app"
    ln -s $STAGE/justScope-mac-$version-$build.zip $STAGE/justScope-mac.zip
    files=($STAGE/justScope-mac.zip $STAGE/justScope-mac-$version-$build.zip)
    tag=v$version-build$build; title="justScope beta $version ($build) – Mac, iPhone, iPad"; latest=true
    facts="Mac $version ($build), Developer ID signed and notarized."
    ;;
  ios)
    version=${args[1]:-}; build=${args[2]:-}
    [[ -n $version && -n $build && $TF == https://testflight.apple.com/* ]] || die "ios needs <version> <build> --testflight https://testflight.apple.com/join/…"
    tag=v$version-build$build; title="justScope beta $version ($build) – Mac, iPhone, iPad"
    facts="iPhone and iPad $version ($build): TestFlight $TF"
    ;;
  *) die "first argument: android, mac or ios" ;;
esac

# Fixed names (searchingfool-publishing 2026-12-26 08:56, option a): .../releases/latest/download/justScope-android.apk and
# .../justScope-mac.zip must both keep working whichever platform released last. So a release that becomes "latest"
# also carries the other platform's current fixed-name file, copied from the release that is latest now.
if [[ $latest == true ]]; then
  for other in justScope-android.apk justScope-mac.zip; do
    (( ${files[(I)*/$other]} )) && continue
    mkdir -p $STAGE/carry
    if gh release download --repo $REPO --pattern $other --dir $STAGE/carry >/dev/null 2>&1 && [[ -s $STAGE/carry/$other ]]; then
      files+=($STAGE/carry/$other); say "carrying forward the current $other from the latest release"
    fi
  done
fi
exists=0; gh release view $tag --repo $REPO >/dev/null 2>&1 && exists=1
if (( exists )); then
  have=$(gh release view $tag --repo $REPO --json assets -q '.assets[].name')
  for f in $files; do grep -qx "${f:t}" <<< "$have" && die "$tag already has ${f:t}; a release file is never replaced (make a new build)"; done
fi
notes=$STAGE/notes.md
# Release notes are searchingfool-publishing's text (agreed 2026-12-26 08:20): notes/<tag>.md, Czech and English in one
# file, in their clone of SearchingFool/justScope. Read only, never edited here. --notes <file> overrides.
PAGES=${JUSTSCOPE_PAGES:-$HOME/LocalProjects/GitHubProjectsDocuments/justScope}
if [[ -z $NOTES && -d $PAGES/.git ]]; then
  git -C $PAGES pull -q --ff-only 2>/dev/null || say "could not update $PAGES; using its current notes"
  [[ -s $PAGES/notes/$tag.md ]] && NOTES=$PAGES/notes/$tag.md
fi
(( PUBLISH )) && [[ -z $NOTES ]] && die "no release notes for $tag (searchingfool-publishing writes notes/$tag.md in SearchingFool/justScope)"
if [[ -n $NOTES ]]; then cat $NOTES > $notes; say "notes: $NOTES"
elif (( exists )); then gh release view $tag --repo $REPO --json body -q .body > $notes
else print "DRAFT – release notes to come from searchingfool-publishing.\n\n$facts" > $notes; fi
[[ $platform == ios ]] && ! grep -qF "$TF" $notes && print "\n**iPhone / iPad:** TestFlight – $TF" >> $notes

say "release $tag in $REPO (exists: $exists), files: ${(j:, :)${(@)files:t}}, latest: $latest, publish: $PUBLISH"
(( DRY )) && { say "dry run: nothing changed"; exit 0; }
if (( exists )); then
  (( ${#files} )) && { gh release upload $tag $files --repo $REPO || die "upload failed"; }
  [[ -n $NOTES || $platform == ios ]] && { gh release edit $tag --repo $REPO --notes-file $notes >/dev/null || die "notes not updated"; }
else
  gh release create $tag $files --repo $REPO --title "$title" --notes-file $notes --draft --latest=$latest >/dev/null || die "release not created"
fi
if (( PUBLISH )); then
  grep -q "^DRAFT – release notes to come" $notes && die "notes are still the placeholder; publish with --notes <file> from searchingfool-publishing"
  gh release edit $tag --repo $REPO --draft=false --latest=$latest >/dev/null || die "not published"
  say "PUBLISHED: https://github.com/$REPO/releases/tag/$tag"
  if [[ $latest == true ]]; then
    for f in $files; do
      [[ ${f:t} == justScope-android.apk || ${f:t} == justScope-mac.zip ]] || continue
      code=$(curl -sL -o $STAGE/check -w "%{http_code}" https://github.com/$REPO/releases/latest/download/${f:t})
      [[ $code == 200 ]] && cmp -s $STAGE/check ${f:A} && say "fixed link gives this ${f:t}" || die "fixed link check failed for ${f:t} (HTTP $code)"
    done
  fi
else
  say "DRAFT: https://github.com/$REPO/releases (not public until --publish)"
fi
