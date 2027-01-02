# Public releases (SearchingFool/justScope)

**File:** Tools/Release/README.md (in the justScope repository)
**Description:** How a tested build becomes a public release in SearchingFool/justScope: who does what, the
pipeline script, and the one-time Mac signing setup.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
**Created:** 2026-12-26
**Last Updated:** 2027-01-01
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 archive stamp)

The public repo https://github.com/SearchingFool/justScope holds only the download page (README) and the
releases: no code, no issues (operator 2026-12-26, "just for releasing the different versions and builds").
Support stays with searchingfool-publishing (justscope@searchingfool.com and the website).

They are **beta** releases (operator 2026-12-26: "beta releases at this time not production per se ... but we
want to give people an easy way to download and update"). Titles and the download page say beta; production
goes through the App Store and Google Play. They are not flagged "pre-release" on GitHub, because the
always-newest Android link (`releases/latest/download/…`) skips pre-releases.

## Who does what

- **iphonescope** builds, signs and checks the files, and runs `publish-github-release.sh`, which makes a
  **draft** release.
- **searchingfool-publishing** writes the public wording (release notes, download page) in Czech and English
  and reviews each draft.
- **The operator** says go; only then is the draft published (`--publish`).

## Per platform

| Platform | What users get | Link |
|---|---|---|
| Android | `justScope-android.apk` | always-newest: `https://github.com/SearchingFool/justScope/releases/latest/download/justScope-android.apk`  |
| Mac | `justScope-mac.zip` (and a versioned copy), Developer ID signed and notarized | always-newest: `https://github.com/SearchingFool/justScope/releases/latest/download/justScope-mac.zip` |
| iPhone / iPad | no file (Apple allows no app download); the TestFlight link in the release notes, later the App Store | the release page |

Whichever Android or Mac release is published last becomes "latest", and the script copies the other
platform's current fixed-name file into it, so both always-newest links keep working (agreed with
searchingfool-publishing 2026-12-26). iPhone/iPad entries never change "latest".

## Every archive passes the stamp check before export or upload

Each iPhone/iPad or Mac archive must pass this before it is exported, uploaded to App Store Connect or
TestFlight, or published:

    zsh Tools/Release/check-archive-stamp.sh /tmp/justscope-ios.xcarchive

It fails when the archived app's Info.plist lacks `JustScopeBuildDate` or `JustScopeRevision` (shown in About
and in diagnostics), when the revision ends in `-dirty` (archived with uncommitted changes), or when
`codesign --verify --deep --strict` fails (the stamp must be written before signing). Do not upload an archive
that fails; fix it and archive again. `--allow-dirty` is for local checks only.

Why: the build 12 archive (2027-01-01) printed "justScope build date stamped" but shipped without both keys.
Xcode's script sandbox (`ENABLE_USER_SCRIPT_SANDBOXING`) let the stamp phase read the Info.plist but not write
it in the archive's install location, and PlistBuddy reports that failure without failing. The Info.plist is now
an output of the "Stamp build metadata" phase, and `Config/stamp-build.sh` reads both keys back and fails the
build when they did not land. It was not only archives: every Debug build in Xcode's usual derived data folder
(`~/Library/Developer/Xcode/DerivedData`) lacked the keys too. Builds with derived data under `/tmp` (the device
test scripts) had them, most likely because `/tmp` is a link to `/private/tmp` and the sandbox rules name the
`/tmp` paths.

## Steps

Android, after `android/tools/make_tester_folder.sh` (it already enforces the layout-matrix PASS):

    zsh Tools/Release/publish-github-release.sh android ~/Downloads/justScope-android-<version>-<date>

Mac, from a clean checkout of the release commit (never from a worktree with uncommitted changes). Xcode signs
with a cloud-managed Developer ID certificate and sends the app to Apple's notary service through the Apple
account signed in to Xcode (no local certificate or notarytool password needed; verified 2026-12-26, notarized
in about a minute):

    xcodebuild -project DigiScope.xcodeproj -scheme DigiScope -configuration Release -destination 'generic/platform=macOS,variant=Mac Catalyst' -archivePath /tmp/justscope-mac.xcarchive -allowProvisioningUpdates archive
    xcodebuild -exportArchive -archivePath /tmp/justscope-mac.xcarchive -exportOptionsPlist Tools/Release/export-developer-id-notarize.plist -exportPath /tmp/justscope-mac-upload -allowProvisioningUpdates
    xcodebuild -exportNotarizedApp -archivePath /tmp/justscope-mac.xcarchive -exportPath /tmp/justscope-mac-notarized
    zsh Tools/Release/publish-github-release.sh mac /tmp/justscope-mac-notarized/DigiScope.app

The third command says "processing and not ready" until Apple has finished; repeat it every 30 s.
`export-developer-id.plist` (signing only, no notarization) is for local checks.

iPhone / iPad, once a public TestFlight link exists:

    zsh Tools/Release/publish-github-release.sh ios 1.1.0 9 --testflight https://testflight.apple.com/join/<code>

Then, with publishing's notes and the operator's go:

    zsh Tools/Release/publish-github-release.sh <same arguments> --notes <notes.md> --publish

The script refuses: an APK not signed with the tester key, a folder without a layout-matrix PASS, a Mac app
that is not Developer ID signed, notarized and stapled, a file that a release already has (files are never
replaced), and publishing with placeholder notes. `--dry-run` checks and changes nothing.

## One-time Mac setup (operator)

A downloaded Mac app opens without warnings only when it is signed with a **Developer ID Application**
certificate and notarized by Apple. The only setup is an Apple account signed in to Xcode: Xcode → Settings… →
**Apple Accounts** (Xcode 27) → + → sign in with the developer account (done 2026-12-26). Xcode then creates
the Developer ID certificate in the cloud during export and notarizes through that account.

Mac through TestFlight instead (agreed with searchingfool-publishing as the simpler beta route) needs no
Developer ID at all: the Mac platform on the App Store Connect app record and an App Store upload of the Mac
archive (the operator's).
