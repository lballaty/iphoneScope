# Public releases (SearchingFool/justScope)

**File:** Tools/Release/README.md (in the justScope repository)
**Description:** How a tested build becomes a public release in SearchingFool/justScope: who does what, the
pipeline script, and the one-time Mac signing setup.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
**Created:** 2026-12-26
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)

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
| Android | `justScope-android.apk` | always-newest: `https://github.com/SearchingFool/justScope/releases/latest/download/justScope-android.apk` (Android releases are the ones marked "latest") |
| Mac | `justScope-mac-<version>-<build>.zip`, Developer ID signed and notarized | the release page |
| iPhone / iPad | no file (Apple allows no app download); the TestFlight link in the release notes, later the App Store | the release page |

## Steps

Android, after `android/tools/make_tester_folder.sh` (it already enforces the layout-matrix PASS):

    zsh Tools/Release/publish-github-release.sh android ~/Downloads/justScope-android-<version>-<date>

Mac, from a release branch (the archive and the export need the Developer ID setup below):

    xcodebuild -project DigiScope.xcodeproj -scheme DigiScope -configuration Release -destination 'generic/platform=macOS,variant=Mac Catalyst' -archivePath /tmp/justscope-mac.xcarchive -allowProvisioningUpdates archive
    xcodebuild -exportArchive -archivePath /tmp/justscope-mac.xcarchive -exportOptionsPlist Tools/Release/export-developer-id.plist -exportPath /tmp/justscope-mac-devid -allowProvisioningUpdates
    ditto -c -k --keepParent /tmp/justscope-mac-devid/DigiScope.app /tmp/justscope-mac-notarize.zip
    xcrun notarytool submit /tmp/justscope-mac-notarize.zip --keychain-profile justscope-notary --wait
    xcrun stapler staple /tmp/justscope-mac-devid/DigiScope.app
    zsh Tools/Release/publish-github-release.sh mac /tmp/justscope-mac-devid/DigiScope.app

iPhone / iPad, once a public TestFlight link exists:

    zsh Tools/Release/publish-github-release.sh ios 1.1.0 9 --testflight https://testflight.apple.com/join/<code>

Then, with publishing's notes and the operator's go:

    zsh Tools/Release/publish-github-release.sh <same arguments> --notes <notes.md> --publish

The script refuses: an APK not signed with the tester key, a folder without a layout-matrix PASS, a Mac app
that is not Developer ID signed, notarized and stapled, a file that a release already has (files are never
replaced), and publishing with placeholder notes. `--dry-run` checks and changes nothing.

## One-time Mac setup (operator)

A downloaded Mac app opens without warnings only when it is signed with a **Developer ID Application**
certificate and notarized by Apple. On 2026-12-26 this Mac had neither (export said "No signing certificate
Developer ID Application found", and Xcode had no account signed in for command-line export).

1. Xcode → Settings… → Accounts. If the Apple account is not listed, click + and sign in.
2. Select the account, select the team, click "Manage Certificates…".
3. Click + (bottom left) → "Developer ID Application". Only the account holder can create it.
4. Make an app-specific password: account.apple.com → Sign-In and Security → App-Specific Passwords.
5. In Terminal, store it for notarization (it asks for the password):

       xcrun notarytool store-credentials justscope-notary --apple-id <apple id email> --team-id <team id>
