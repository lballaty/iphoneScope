#!/usr/bin/env python3
# File: Tools/DeviceTests/check-test-guards.py
# Description: Mac check (source scan) for the rules the device tests need to judge the app fairly, each from a test that
#              FAILED in build 13 regression 2 (2026-12-31, iPhone 12 camera, iPad remote) although the app was right:
#                1. LayoutMatrixUITests: every "inside:<id>" in allowedOverlaps names a container listed in insideContainers
#                   (the transfer reminder's entry named the tab row "panelTabs", which the overlap check never compares:
#                   it compares the tab buttons, so IOS-CAM-STATE-TRANSFER-REMINDER failed on 7 by-design overlaps).
#                2. ControlsTest margin taps: the lens is compared only with the focus locked (C119: continuous autofocus
#                   moved the lens 0.7686 -> 0.7725 by itself after a tap the app had ignored).
#                3. ControlsTest steps wait at least 8 s for the camera's readback and log slow ones; the camera phone
#                   times its readback (R11: answered in 5.7 s on a hot phone, the wait was 4 s).
#                4. fast-adjustment-same-instant waits for Off to show on the remote before its presses (R13: checked 0.5 s
#                   after Off was sent and still showed High).
#              From the iPad Air run 2026-12-31 (same: the app was right, the tests were not):
#                5. The remote judges a disabled Live view chip by the camera phone's hot pause (shown/cam.enhancedPaused),
#                   not its own heat ("chip disabled … while thermal is nominal" on the iPad, the iPhone 12 serious).
#                6. The layout matrix touches a Scope / No scope part until it is selected (the iPad's AssistiveTouch
#                   button lay over the Scope part's middle: "not back in Scope").
#                7. The random session wakes a dark screen before each gesture (a random touch accepted the Power saver
#                   suggestion, the screen went dark, the next tab touch woke it: "tab Colour not selected").
#              From the build 13 upload gate (iPhone 12 full camera-only run 2026-12-31; photos were saved and counted):
#                8. Counts shown by SwiftUI are read past 999 ("1,108 selected"); no bare Int(label.split(" ").first).
#                9. The Settings sheet's configuration row, ⋯ and Load are scrolled into view before the touch.
#               10. Review's photo number is drawn (a strip above the photo on a compact width) and the swipe test reads it.
#              Usage: check-test-guards.py [repo root] (run by Tools/run-mac-checks.sh as TestGuards). Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a3417d015d3a76998)
# Created: 2026-12-31
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 iPad run fixes): checks 5–7
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate4): check 14, the EV check takes the metering correction off once (in the readback)
# Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a0add3608fcd21a60): check 15, the remote user tests run with the camera in Scope (put back
#               by ui-tests.sh, checked by the tests, logged by the remote); check 16, the ⋯ button's hold through
#               LateHoldRule
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
matrix = open(os.path.join(root, "DigiScopeUITests", "LayoutMatrixUITests.swift"), encoding="utf-8").read()
controls = open(os.path.join(root, "DigiScope", "ControlsTest.swift"), encoding="utf-8").read()
failures = 0


def check(name, ok, detail=""):
    global failures
    print(f"{'PASS' if ok else 'FAIL'} {name}{(' – ' + detail) if detail and not ok else ''}")
    if not ok:
        failures += 1


# 1. inside: containers.
start = matrix.find("private let allowedOverlaps")
end = matrix.find("]\n", start)
allowed = matrix[start:end] if start >= 0 and end > start else ""
used = sorted(set(re.findall(r'"inside:([^"]+)"', allowed)))
m = re.search(r"static let insideContainers = \[([^\]]*)\]", matrix)
listed = set(re.findall(r'"([^"]+)"', m.group(1))) if m else set()
check("layout matrix: allowedOverlaps found", bool(allowed))
check("layout matrix: insideContainers list found", bool(m))
missing = [u for u in used if u not in listed]
check(f"layout matrix: every inside:<id> is a listed container ({len(used)} used)", not missing, f"not listed: {missing}")
check("layout matrix: insideFrames is filled from insideContainers", "Self.insideContainers.contains($0.id)" in matrix)
check("layout matrix: the transfer reminder is allowed over the tab buttons",
      '("inside:transferReminder", "inside:panelTabs"' in allowed and '("transferReminder", "inside:panelTabs"' in allowed)

# 2. Margin taps.
m2 = re.search(r"static func marginTapFocusChecks\(_ c: Ctx\) -> \[Check\] \{(.*?)\n    \}", controls, re.S)
body = m2.group(1) if m2 else ""
check("controls: margin taps use marginTapFocusChecks", "same(c, frameToo: frameToo) + Self.marginTapFocusChecks(c)" in controls)
check("controls: lens compared only when the focus was locked",
      'if c.prev?.focus == "locked"' in body and body.find('"lens unchanged"') > body.find('if c.prev?.focus == "locked"') >= 0)
check("controls: under autofocus the focus must stay in autofocus", "focus stays in continuous autofocus" in body)

# 3. Readback wait.
m3 = re.search(r"static let readbackWait: Double = ([\d.]+)", controls)
check("controls: readback wait at least 8 s", bool(m3) and float(m3.group(1)) >= 8, m3.group(1) if m3 else "not found")
check("controls: a slow readback is logged", "slow readback: the camera answered after" in controls)
check("controls: the old 40 x 0.1 s readback loop is gone", "for _ in 0..<40 {\n            if let r = d.readback()" not in controls)
check("controls: the camera phone times its readback", "ControlsTest.readbackTiming(cameraMs:" in controls
      and "read in %.0f ms (camera %.0f ms, live frames %.0f ms)" in controls)

# 4. Same-instant waits for Off.
i = controls.find('fastShots("fast-adjustment-same-instant"')
block = controls[i:i + 1500] if i >= 0 else ""
wait = block.find("while self.d.shown()?.picture.haze != .off")
guard = block.find('return "haze is not Off before the presses')
check("controls: same-instant waits for Off to show before checking it", 0 <= wait < guard, f"wait at {wait}, check at {guard}")

# 5–7. iPad Air run 2026-12-31 (iPad remote, iPhone 12 camera), three test FAILs where the app was right.
users = open(os.path.join(root, "DigiScopeUITests", "ControlsUserTests.swift"), encoding="utf-8").read()
sim = open(os.path.join(root, "DigiScopeUITests", "UserSimulation.swift"), encoding="utf-8").read()
support = open(os.path.join(root, "DigiScope", "UITestSupport.swift"), encoding="utf-8").read()
# 5. A disabled Live view chip on the remote is judged by the camera phone's hot pause, not the iPad's heat.
check("ui: the readout carries the camera phone's hot pause (enhancedPaused)",
      '("enhancedPaused", "\\(s.viewEnhancementPaused)")' in support)
i5 = users.find('u.report("Live view chip"')
chip = users[max(0, i5 - 1800):i5]
check("ui: the remote's Live view chip uses shown/cam.enhancedPaused",
      's["shown.enhancedPaused"] ?? s["cam.enhancedPaused"]' in chip and 'u.role == .camera ? (heat == "serious"' in chip)
# 6. The Scope / No scope parts are touched until selected (AssistiveTouch over the Scope part's middle).
check("layout matrix: mode switch parts are touched until selected (tapModePart)",
      "private func tapModePart(" in matrix and "tapModePart(segmentedScope" in matrix and "tapModePart(segmentedNo" in matrix)
# 7. The random session wakes a dark screen before each gesture (a random touch on the Power saver suggestion).
loop = users[users.find("static func randomSession"):]
loop = loop[:loop.find("let roll = rng.next(in: 0...99)")]
check("ui: the random session wakes a dark screen before each gesture",
      'u.wakeScreenIfDark(before: "random gesture' in loop and "func wakeScreenIfDark(before what: String)" in sim)

# 8–9. Build 13 upload gate, iPhone 12 full camera-only run 2026-12-31 (the app was right, the tests were not).
# 8. A count shown by SwiftUI is locale-formatted ("1,108 selected"): no UI test reads a label's number with a bare
#    Int(label.split(" ").first), which is nil past 999 (reviewselect read -1/0 while the app logged 1108 -> 1110).
uitests_dir = os.path.join(root, "DigiScopeUITests")
bare = []
for name in sorted(os.listdir(uitests_dir)):
    if name.endswith(".swift"):
        for n, line in enumerate(open(os.path.join(uitests_dir, name), encoding="utf-8"), 1):
            if re.search(r'Int\(\s*\w+(\.\w+)*\.label\.split\(separator: " "\)\.first', line):
                bare.append(f"{name}:{n}")
check("ui tests: no label number read with a bare Int(label.split(\" \").first) (fails past 999)", not bare, ", ".join(bare))
review = open(os.path.join(uitests_dir, "ReviewSelectDeviceTests.swift"), encoding="utf-8").read()
check("reviewselect: the select count drops grouping separators and logs the raw label",
      "static func selectedCount(_ label: String) -> Int?" in review and "first.filter { !\",.'" in review
      and 'print("REVIEWSELECT count \\(what): label' in review)
# 9. The Settings sheet's configuration row, its ⋯ and its Load row are scrolled into view before the touch (17
#    configurations below the start-up, In use and Framings sections: "row “Moon” not found" with the sheet open).
i9 = users.find("static func setups(_ u: UserSimulation)")
setups_body = users[i9:users.find("// MARK: Human mistakes", i9)] if i9 >= 0 else ""
check("ui: setups scrolls the configuration row, ⋯ and Load into view (reveal)",
      setups_body.count("u.reveal(") >= 3 and "u.waitFor(row, 3) { row.tap() }" not in setups_body
      and "guard u.waitFor(more, 3) else" not in setups_body, "setups() not found" if i9 < 0 else "")
check("ui: setups uses the list's last configuration when none is in use (not a SKIP that leaves the scroll untested)",
      'NSPredicate(format: "identifier BEGINSWITH %@", "config.more.")' in setups_body and "using the list's last of" in setups_body)

# 10. Review's photo number is a strip above the photo on a compact width (the bar's title, and a shrinking principal
#     item, were dropped at 320 pt beside Blink, 100% and Edit: "2 of 1,135" only as the bar's identifier), and the
#     swipe test reads that drawn text.
photo_view = open(os.path.join(root, "DigiScope", "Review", "ReviewPhotoView.swift"), encoding="utf-8").read()
i10 = photo_view.find("private func photoNumberStrip(")
strip = photo_view[i10:i10 + 2400] if i10 >= 0 else ""
check("review: on a compact width the photo number is a strip above the photo, the text's own width logged",
      'accessibilityIdentifier("review.position")' in strip and "photo number shown:" in strip
      and "text \\(textWidth) pt in a strip \\(stripWidth) pt" in strip and "NOT SHOWN IN FULL" in strip
      and "if sizeClass == .compact, let asset { photoNumberStrip(asset) }" in photo_view
      and "ToolbarItem(placement: .principal) { EmptyView() }" in photo_view)
check("reviewselect: the swipe test reads the drawn photo number (review.position, width > 0)",
      'matching(identifier: "review.position")' in review and "e.frame.width >= 1" in review
      and "app.staticTexts.matching(NSPredicate(format: \"label BEGINSWITH %@\", \"\\(n) of \"))" not in review)
check("reviewselect: the photo number strip is checked in Czech on the device (testPhotoNumberStripCzech)",
      "func testPhotoNumberStripCzech()" in review and 'openReview(language: "cs", locale: "cs_CZ")' in review
      and "no copy of the photo number in the bar" in review)
check("review: no bar title on a compact width (iOS 26 drew it cut to \"1\" beside the back button)",
      '.navigationTitle(sizeClass == .compact ? "" :' in photo_view)

# 11. The camera phone's Settings sheet is a QuietSheet like the remote's (a plain .sheet on the camera screen rebuilt it
#     with every readout, 4-6 times a second: SETTINGS_SHEET_REDRAWS FAIL, and a ⋯ tap logged "shown" while the
#     screenshot showed no action rows), its redraw key includes the open actions, and the ⋯ state is read back.
camera_screen = open(os.path.join(root, "DigiScope", "CameraScreen.swift"), encoding="utf-8").read()
setups_view = open(os.path.join(root, "DigiScope", "SetupsView.swift"), encoding="utf-8").read()
check("camera: the Settings sheet is presented through QuietSheet (no plain .sheet(isPresented: $showSetups))",
      ".background(QuietSheet(isPresented: $showSetups," in camera_screen and ".sheet(isPresented: $showSetups)" not in camera_screen)
check("settings sheet: the redraw key includes the open ⋯ actions and mount choices",
      '"\\(actionsFor ?? "")|\\(mountFor ?? "")"' in setups_view)
check("settings sheet: the open ⋯ and mount reach the list as values (ThemedList's closure compared by what it captures)",
      "list(state, openActions: actionsFor, openMount: mountFor)" in setups_view
      and "let _ = (openActions, openMount)" in setups_view
      and "configurationRow(config, s, actionsOpen: openActions == config.name)" in setups_view
      and "if actionsFor == config.name" not in setups_view)
check("settings sheet: ⋯ logs the rows drawn and reads its state back 0.5 s later",
      "settings sheet: action rows drawn for" in setups_view and "configuration actions 0.5 s later:" in setups_view)

# 12. Container views build their content in the caller's body and keep it as a view, never as a closure run in their
#     own body: a closure judged unchanged left rows shown or hidden by the caller's @State stale (Settings ⋯ rows; the
#     Connector's "Copied", Appearance's notice, Review's Info rows had the same shape). Every view in the app that keeps
#     a "() -> Content" closure is listed; only views keyed on purpose (StableMenu, QuietSheet) may.
theme_store = open(os.path.join(root, "DigiScope", "ThemeStore.swift"), encoding="utf-8").read()
for wrapper in ("ThemedForm", "ThemedList"):
    i12 = theme_store.find(f"struct {wrapper}<Content: View>: View {{")
    body12 = theme_store[i12:i12 + 400] if i12 >= 0 else ""
    check(f"theme: {wrapper} keeps its content as a view built in the caller's body",
          "private let content: Content" in body12 and "init(@ViewBuilder content: () -> Content) { self.content = content() }" in body12
          and "() -> Content\n" not in body12.split("init(")[0], f"{wrapper} not found" if i12 < 0 else "")
keyed_ok = {"StableMenu.swift"}
closure_holders = []
for dirpath, _, names in os.walk(os.path.join(root, "DigiScope")):
    for name in names:
        if name.endswith(".swift"):
            text = open(os.path.join(dirpath, name), encoding="utf-8").read()
            if re.search(r"(let|var) content: \(\) -> Content", text) and name not in keyed_ok:
                closure_holders.append(name)
check("app: no view keeps a '() -> Content' closure outside the keyed StableMenu/QuietSheet", not closure_holders,
      ", ".join(closure_holders))
# 13. The Settings sheet does not read the dismiss action in its own body (it changes while the sheet is dragged or
#     scrolled: SETTINGS_SHEET_REDRAWS FAIL, 391 drawings in 152 s); Done reads it in SetupsDoneButton.
i13 = setups_view.find("struct SetupsSheet: View, Equatable {")
sheet_props = setups_view[i13:setups_view.find("var body: some View {", i13)] if i13 >= 0 else ""
check("settings sheet: no @Environment(\\.dismiss) in SetupsSheet; Done is SetupsDoneButton",
      "@Environment(\\.dismiss) private var" not in sheet_props and "ToolbarItem(placement: .confirmationAction) { SetupsDoneButton() }" in setups_view
      and "private struct SetupsDoneButton: View {" in setups_view)
# 14. The EV agreement check and the metering correction (camera = EV + correction). The camera readback already takes
#     the correction off (CameraModel.deviceReadback: d.exposureTargetBias - meterBias), so the check compares dev.bias
#     as it is and accepts the correction as the one offset only when it changed between camera and readback (build 13
#     gate round 4: taking it off twice failed UC27 and UC2/UC6/UC7/UC8 with "expected 0.05 … got -0.25").
camera_model = open(os.path.join(root, "DigiScope", "CameraModel.swift"), encoding="utf-8").read()
check("ui: the readout carries the metering correction (meterBias)", '("meterBias", String(format: "%.2f", s.meteringCorrection ?? 0))' in support)
check("ui: the camera readback reports the person's EV (correction taken off once, in the app)",
      "bias: d.exposureTargetBias - ringShare" in camera_model)
check("ui: shown EV is compared with dev.bias as it is; the correction is only the raced offset",
      'let direct = Self.near("shown EV", b, shown, 0.06)' in sim and "b - meter, shown, 0.06" in sim)

# 15. The remote user tests are written for Scope. The camera's Setups step loads "Portrait" (No scope) and the mode is
#     saved, so ui-tests.sh puts the camera back in Scope before the remote's session, the readout carries the mode, the
#     remote tests check it first, and the remote logs the camera phone's mode (iPad Air run 2027-01-01: every remote
#     focus and zoom step failed, the camera refusing "focus set to lens 0.4 … can't lock a lens position").
ui_tests_sh = open(os.path.join(root, "Tools", "DeviceTests", "ui-tests.sh"), encoding="utf-8").read()
controls_user = open(os.path.join(uitests_dir, "ControlsUserTests.swift"), encoding="utf-8").read()
remote_link = open(os.path.join(root, "DigiScope", "RemoteLink.swift"), encoding="utf-8").read()
i15 = ui_tests_sh.find('ui_group "$R" remote')
before_remote = ui_tests_sh[:i15] if i15 >= 0 else ""
check("ui: the camera is put back in Scope before the remote's session (ui-tests.sh)",
      re.search(r'cam camera_running \d+ -diagPutBackKeys \'\{"present":\{[^}]*"scopeMode":"scope"', before_remote) is not None)
check("ui: the readout carries scopeMode", '("scopeMode", s.shownScopeMode.rawValue)' in support)
i15r = controls_user.find("final class RemoteUserTests")
remote_tests = controls_user[i15r:controls_user.find("func testFocusExposureColour()", i15r)] if i15r >= 0 else ""
check("ui: the remote user tests check the camera phone is in Scope first",
      'u.report("camera phone in Scope"' in remote_tests and 's["shown.scopeMode"]' in remote_tests)
check("ui: the remote logs the camera phone's mode [LINK_SCOPE_MODE]", "[LINK_SCOPE_MODE]" in remote_link)
# The Setups step itself puts the mode back after its load (the session's tests run in name order: the remote's sideways
# ZoomShootScreen left the upright one in No scope, run 2027-01-02 10:59).
i15s = controls_user.find("static func setups(_ u: UserSimulation)")
setups_body = controls_user[i15s:controls_user.find("static func scopeMode(", i15s)] if i15s >= 0 else ""
check("ui: the Setups step notes the mode first and switches it back after the load (modeBack)",
      "let startMode = scopeMode(u)" in setups_body and "modeBack(u, to: startMode)" in setups_body
      and 'same("camera mode", mode, s, "cam.scopeMode")' in controls_user)
# The "Photos are saved on" reminder a load leaves (kept by the camera phone until OK) covers the tab row: closed by the
# Setups step and at each remote test's start (run 2027-01-02 12:23: upright "tab Zoom not selected", tap on the card).
check("ui: the Setups step and each remote test's start close the transfer reminder",
      'closeTransferReminder(u, after: "the load")' in setups_body
      and 'Sweeps.closeTransferReminder(u, after: "the launch")' in remote_tests)

# 16. Every hold goes through the late-tap rule (LateHoldRule via HoldCenter.recognized), the UIKit ⋯ button too: its
#     long press called HoldCenter.fired directly, so a 58 ms tap the busy main thread delivered late turned Night on and
#     the menu never opened (iPhone 12 LoupeHit 2027-01-02 10:23:37, thermal critical: "menu opens (top row Grid)" FAIL).
hold_menu = open(os.path.join(root, "DigiScope", "HoldMenuButton.swift"), encoding="utf-8").read()
i16 = hold_menu.find("@objc private func held(")
held_body = hold_menu[i16:hold_menu.find("\n    }\n", i16)] if i16 >= 0 else ""
check("holds: the ⋯ button's long press is judged by LateHoldRule (HoldCenter.recognized with lateTap)",
      "HoldCenter.shared.recognized(hold, lateTap:" in held_body and "HoldCenter.shared.fired(" not in held_body)

print("check-test-guards: all passed" if failures == 0 else f"check-test-guards: {failures} FAILED")
sys.exit(0 if failures == 0 else 1)
