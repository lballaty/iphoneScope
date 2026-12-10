# DigiScope release plan

## Launch decision

- Release DigiScope as a free download. Prepare an optional one-time tip at the App Store price point closest to €3. Keep the camera and remote fully usable whether a tip is paid, cancelled, or unavailable. Put the tip under **Support DigiScope**, away from first launch and the shooting controls.
- Working assumption for the initial release is voluntary support for personal and commercial users. If a commercial fee is required from day one, settle the terms before submitting the public release. The proposed alternative is €15 once per operator, covering their scope phone and companion remote, including replacement devices. Define paid client assignments and work done for a business as commercial. Allow ordinary hobby use and incidental print sales under the personal terms.
- The GitHub repository is already public and the current checkout has no root software license. Decide source redistribution and derivative-work terms separately from app pricing. If upstream submission and attribution remain requirements, have those terms reviewed before adding a source license. Do not promise fork or redistribution rights in release materials before that decision.
- The operator confirmed that TestFlight approval has already been requested. The fleet lead reports that build 1 was sent to beta review and build 2 was uploaded. Check the current status of both builds in App Store Connect. Public App Store review is a separate submission.

## Prepared for review

Initial listing subtitle — **Camera for spotting scopes**.

Initial description — Use your iPhone to photograph birds, wildlife, and the Moon through a spotting scope or telescope. Keep the camera on one lens and control focus and exposure yourself. Use a second iPhone or an iPad as a remote with a live view so you can shoot without touching the phone on the scope.

Screenshot set — camera and manual focus, remote live view, and capture options. Capture these from the selected release build and verify that the listing reflects the features actually shipping. Check the available App Store display name early. Another developer already lists an app called [DigiScope Camera](https://apps.apple.com/us/app/digiscope-camera/id6759603277).

Review notes draft — Camera mode requires an iPhone. The remote runs on a second iPhone or iPad. To try the remote, grant local-network access on both devices, open camera mode on the first iPhone and choose **Use this phone as remote** on the second device. To try capture, grant camera permission on the first iPhone and allow it to add photos to the Photos library when prompted. A scope adapter is useful outdoors, but reviewers can test capture and remote pairing without one. Describe and verify the support purchase in the final notes if included.

Privacy starting point — The inspected checkout uses camera access, Photos add-only access, on-device settings, and encrypted nearby pairing. The privacy manifest declares no tracking and no collected data. Verify the actual release build and any Apple purchase or off-app payment processing before publishing a privacy policy or completing App Privacy. Reuse an existing support or privacy URL if it is current and app-specific.

## Execution

Steps with browser or device actions name the screen and action explicitly. Record the selected build number, product approval and launch checks as they happen. Release prep can continue while app enhancements and beta review are in progress. Coordinate any Swift or Xcode edits in a separate worktree and reserve the paths before changing them.

```yaml
plan:
  title: Release DigiScope with optional support on the App Store and an EU GitHub channel
  goal_validation:
    - The approved App Store version is free to install and its camera and remote work without purchase.
    - The optional support payment is verified where offered.
    - The EU release installs through AltStore PAL using the package hosted on GitHub Releases.
  steps:
    - id: inventory
      description: Establish the checkout, GitHub visibility, and existing beta submission baseline.
      command: gh repo view lballaty/iphoneScope --json visibility,defaultBranchRef; git ls-files 'LICENSE*' 'PRIVACY*' '*StoreKit*'; plutil -lint DigiScope/PrivacyInfo.xcprivacy
      validation: Repository visibility, current branch baseline and tracked policy and StoreKit files are recorded, and existing beta submission is noted from the operator.
      depends_on: []
      fatal_on_failure: true
    - id: check-beta
      description: Confirm the status of the existing TestFlight submission and the build available to external testers.
      command: App Store Connect > Apps > DigiScope > TestFlight > iOS Builds > view current build status and external testing group.
      validation: Record the build number and exact status. Test install via the current public link once Apple allows external testing.
      depends_on: []
      fatal_on_failure: false
    - id: prepare-listing
      description: Prepare store metadata, support and privacy details, and reviewer instructions.
      command: App Store Connect > Apps > DigiScope > App Information and the iOS version page > verify name availability and enter reviewed metadata, screenshots, support URL and review notes. Set the privacy policy URL and privacy answers under App Privacy.
      validation: The preview matches the selected build, URLs load publicly, and a reviewer can follow the two-device pairing instructions.
      depends_on: [inventory]
      fatal_on_failure: true
    - id: prepare-tip
      description: Configure the optional one-time tip product using Apple In-App Purchase.
      command: App Store Connect > Business > Agreements > verify Paid Apps agreement and payment setup, then Apps > DigiScope > In-App Purchases > create a Consumable named Support DigiScope at the selected local price point.
      validation: Confirm the product type, ID, localized name and price, and record its App Store Connect status.
      depends_on: [inventory]
      fatal_on_failure: false
    - id: integrate-tip
      description: Add the optional support purchase to the app through a separately assigned app-code change.
      command: Xcode > DigiScope > add Support DigiScope to the camera menu and wire its StoreKit 2 purchase to the configured consumable product. In App Store Connect, attach the first in-app purchase to the app version that includes it.
      validation: Load the localized price and test successful payment, cancellation, and product unavailability. Confirm launch, capture, saving and pairing remain available without payment or network access to the store. Acknowledge and finish a verified transaction.
      depends_on: [prepare-tip]
      fatal_on_failure: false

    - id: submit-app-store
      description: Submit the tested free release build and any included purchase for public review.
      command: App Store Connect > Apps > DigiScope > iOS version > select the tested build, set the price to Free, select manual release, add for review, and submit when the release owner authorizes submission.
      validation: Record the exact build and submission status, then verify the public listing and a fresh install after release.
      depends_on: [prepare-listing]
      fatal_on_failure: true
    - id: package-eu
      description: Register AltStore PAL as a marketplace and prepare the notarized alternative distribution package.
      command: AltStore developer dashboard > register the Apple Developer ID and obtain the marketplace token, then App Store Connect > add AltStore PAL for DigiScope and submit the selected build for notarization.
      validation: Confirm the notarized package downloads and matches the selected version and build.
      depends_on: [inventory]
      fatal_on_failure: false
    - id: publish-eu
      description: Offer the EU build through GitHub Releases and verify it installs via AltStore PAL.
      command: GitHub > lballaty/iphoneScope > Releases > draft a release with the notarized assets, then configure the AltStore source and its assetURLs and publish when the release owner authorizes it.
      validation: On an eligible EU device, install through AltStore PAL, launch, capture a photo, and pair the remote. Verify any optional support link leads to the correct page and has no access requirement.
      depends_on: [package-eu]
      fatal_on_failure: false
```

Proposed README update for the fleet lead after distribution is verified. Keep the existing TestFlight instructions under the beta heading and add the public App Store link, the AltStore PAL installation link and the support link when those destinations are live.


The tip and EU distribution paths can proceed independently from the public App Store listing prep. If the tip is unfinished when the app is ready, submit the free app and add the tip in a later update. A GitHub release containing the EU package serves as the download host, with AltStore PAL handling installation.

## Baseline checked

- GitHub reports the repository as public with `main` as its default branch.
- The inspected project identifies version 1.0, build 2. A later build with the latest enhancements awaits release-owner approval. The live TestFlight status remains to be verified.
- No tracked root license, standalone privacy policy or StoreKit configuration was found in the inspected checkout.
- The public App Store release, tip account setup and EU release remain pending.

## References

[Apple TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) · [App Review and in-app tips](https://developer.apple.com/app-store/review/guidelines/#payments) · [Apple app privacy requirements](https://developer.apple.com/help/app-store-connect/reference/app-information/app-privacy/) · [AltStore developer guide](https://developer.altstore.io/) · [GitHub Releases asset hosting for AltStore PAL](https://github.com/altstoreio/FAQ/blob/main/developers/make-a-source.md#asseturls-dictionary-of-strings)

## Scope features to evaluate in beta

Compared public competitor documentation with DigiScope's user guide and capture code. The comparison covers documented capabilities. It does not measure image quality or performance across apps. These are candidates for beta feedback, with no change to the launch dependencies above.

| Priority | Candidate | What DigiScope has today and what to evaluate |
| --- | --- | --- |
| 1 | Save and restore scope setups | DigiScope remembers one current setup and lets users zoom past the eyepiece ring. Mountain Mag advertises saved vignette crop. A saved framing entry owns the name, physical setup details and a link to one configuration profile. The configuration profile owns phone zoom and capture settings. Each named framing entry identifies one combination. Entries can describe the same physical setup and link to different configurations, or reuse a configuration across different setups. Verify that selecting an entry shows its physical notes and recalls its linked configuration on both screens. [Mountain Mag](https://epochoutdoors.com/pages/mountain-mag-app) |
| 2 | Focus assistance at the subject | DigiScope has fine manual focus and a centre loupe locally and on the remote. Reeflex adds focus peaking. Try moving the loupe to an off-centre subject first, then compare optional peaking on fine feathers and moon craters. Check whether shimmer or the eyepiece rim produces misleading highlights. [Reeflex](https://reeflexstore.com/en-us/pages/pro-camera-app) |
| 3 | Video stabilization and frame review | DigiScope has standard iOS video stabilization where supported and records silent video at up to 1920 pixels on the long edge. Mountain Mag advertises subject-based live and post stabilization, 4K, frame stepping and still export. Bench-test the same scope in wind and during a deliberate pan. Consider frame review or optional audio as smaller improvements. Prioritize stronger stabilization or 4K only if tests show a worthwhile gain in usable footage, with acceptable crop, panning, heat and remote response. [Mountain Mag](https://epochoutdoors.com/pages/mountain-mag-app) · [Blackmagic Camera](https://www.blackmagicdesign.com/products/blackmagiccamera/techspecs/W-APP-01) |
| 4 | Physical telephoto selection | DigiScope deliberately locks the main 1× camera. Mountain Mag also lets users pick and lock the phone's physical telephoto. Keep 1× as the default. Try an explicit telephoto option only on supported phones with adapters that align to that lens. Compare matched framing, low light, close focus and remote behavior before adding it. [Mountain Mag](https://epochoutdoors.com/pages/mountain-mag-app) |
| 5 | Capture the start of the action | DigiScope's motion-triggered video starts on detection. Nikon and Sony show why pre-capture helps with bird takeoff. Evaluate a short optional video buffer for armed capture, with actual lead-in time, heat and battery measured on an older supported test phone. [Nikon pre-release capture](https://www.nikonusa.com/learn-and-explore/c/tips-and-techniques/the-z-9-pre-release-burst-advantage) |

Start beta feedback with three tasks. Remount the phone and frame the same target, focus an off-centre bird from the remote, then film a gusty tripod scene with a deliberate pan. Record time to ready, sharpness or usable footage, and any crop or heat problem. For telescope users, add a short Moon trial with the current Stack, red night mode and the remote. Keep broader camera features such as Log, LUTs, and stars or meteor modes outside this list until users report a scope-specific need.
