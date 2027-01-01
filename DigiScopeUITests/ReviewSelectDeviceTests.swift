//
// File: DigiScopeUITests/ReviewSelectDeviceTests.swift
// Description: Review multi-select and filter on a real iPhone (Design/Review-Select-And-Filter.md), on the photos of
//              the phone's own justScope albums:
//              - testLongPressSelectsAndFilterNarrows: a long-press on a photo starts select mode ("N selected"),
//                Select all / Select none, Done; ⋯ → Search and filter… → Marked: Unmarked shows "Filtered: X of Y",
//                ✕ clears it.
//              - testDeleteSeveralTakesOnlyTheTwoJustTaken: takes two photos on the camera screen (the shutter, counted by
//                the test strip's local.capturesEnded), checks the justScope total grew by two, selects the two newest
//                by long-press and tap, deletes them through the app's confirmation and the system's, and checks the
//                total is back. It deletes nothing unless both new photos arrived in this phone's albums.
//              - testSwipeBetweenPhotos: swipe left/right on the fitted photo moves to the next/previous photo, starting on
//                the first two neighbouring photos in the grid (a video opens the frame viewer, which has no swipe).
//              Run by Tools/DeviceTests/reviewselect.sh on the camera phone (an iPad is always the remote: skipped).
//              The simulator tests (ReviewModuleTests) cover the same controls at 320 pt with synthetic photos.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               review-swipe): testSwipeBetweenPhotos
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): testSelectFromMenuDeletesTwoJustTaken (select mode from ⋯ → Select photos, two taps,
//               delete the two photos the test just took); the photo-taking and deleting shared by both delete tests
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 regression fixes): the two photos are taken in Single with the timer off, whatever mode was left
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 fixes 2): testSwipeBetweenPhotos starts on two neighbouring photos, not cell 0 (a video since the
//               video settings test)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 upload-gate fixes): the "N selected" count is read past 999 ("1,108 selected"), raw label logged
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 settings sheet fixes): testPhotoNumberStripCzech (the photo number strip in Czech, screenshot kept)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): Select none checks the button offers "Select none" first; a photo unticked by a
//               touch the test did not make is named and re-ticked; "0 selected" is waited for (3 s)
//

#if !targetEnvironment(simulator)
import XCTest
import UIKit

final class ReviewSelectDeviceTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("REVIEWSELECT \(name) \(ok ? "PASS" : "FAIL")")
        app.terminate()
    }

    private func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }
    private func cell(_ i: Int) -> XCUIElement { app.buttons["review.cell.\(i)"] }

    /// Review as the app's root (-diagReviewModule YES), the justScope source chosen.
    private func openReview(language: String = "en", locale: String = "en_US") throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        app.launchArguments = ["-diagCapture", "YES", "-diagReviewModule", "YES", "-isRemoteMode", "NO",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        let row = app.segmentRow("review.source")
        XCTAssertTrue(row.waitForExistence(timeout: 15), "Review's source row")
        row.buttons["justScope"].firstMatch.tap()
        XCTAssertTrue(cell(0).waitForExistence(timeout: 20), "at least one justScope photo on this phone (the suite takes some first)")
    }

    /// The number in the select bar's "N selected" (or "N selected, M hidden by the filter"). SwiftUI formats the count
    /// for the locale, so past 999 the English label is "1,108 selected": the grouping separators are dropped before
    /// reading it (build 13 iPhone 12 full run 2026-12-31 15:49: the app logged "select: all -> 1108 selected" and
    /// "1110 selected" after two photos, the test read Int("1,108") = nil → -1 and 0, skipped both delete tests and
    /// failed "Select all" on a correct app). nil, with the raw label logged, when there is no number at all.
    static func selectedCount(_ label: String) -> Int? {
        let first = label.split(separator: " ").first.map(String.init) ?? ""
        let digits = first.filter { !",.'\u{00A0}\u{202F}".contains($0) }
        return digits.isEmpty || !digits.allSatisfy(\.isNumber) ? nil : Int(digits)
    }

    /// Reads the select bar's count, logging the raw label; a label with no number fails the test with the label in it.
    private func readCount(_ count: XCUIElement, _ what: String) -> Int {
        let label = count.label
        let n = Self.selectedCount(label)
        print("REVIEWSELECT count \(what): label “\(label)” read as \(n.map(String.init) ?? "no number")")
        XCTAssertNotNil(n, "the select bar's count has a number (\(what)): “\(label)”")
        return n ?? -1
    }

    /// The justScope total, read as "N selected" after Select all (the grid shows only what fits on screen).
    private func total() -> Int {
        cell(0).press(forDuration: 0.8)
        let count = app.staticTexts["review.select.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "select mode by long-press (N selected)")
        button("review.select.all").tap()
        Thread.sleep(forTimeInterval: 0.5)
        let n = readCount(count, "total after Select all")
        button("review.select.done").tap()
        XCTAssertFalse(count.waitForExistence(timeout: 1.5), "Done leaves select mode")
        return n
    }

    func testLongPressSelectsAndFilterNarrows() throws {
        try openReview()
        cell(0).press(forDuration: 0.8)
        let count = app.staticTexts["review.select.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "select mode by long-press")
        XCTAssertEqual(count.label, "1 selected", "the long-pressed photo is ticked")
        button("review.select.all").tap()
        Thread.sleep(forTimeInterval: 0.5)
        let all = readCount(count, "Select all")
        XCTAssertGreaterThanOrEqual(all, 1, "Select all")
        // The one button says "Select none" only while every photo shown is ticked. A touch the test did not make can
        // untick one in between (build 13 gate 2027-01-01, iPhone 12: app log "select: all -> 1233 selected", then a
        // 16 ms tap at 319,583 with no test step behind it; the test read "1,232 selected", its next tap was Select all
        // again and "0 selected" failed on "1,233 selected"). So the label is read before the tap, the stray touch is
        // named, and Select all is tapped once more to reach "Select none"; the app logs every such tap
        // ("select: tap unticked photo N").
        let toggle = button("review.select.all")
        if toggle.label != "Select none" {
            print("REVIEWSELECT Select all left the button on “\(toggle.label)” with “\(count.label)”: a photo was unticked after Select all (look for “select: tap” in the app log); tapping Select all again")
            toggle.tap()
            Thread.sleep(forTimeInterval: 0.5)
            _ = readCount(count, "Select all, again")
        }
        XCTAssertEqual(toggle.label, "Select none", "every photo ticked: the button offers Select none (count “\(count.label)”)")
        toggle.tap()   // "Select none"
        let none = NSPredicate(format: "label == %@", "0 selected")
        let cleared = XCTNSPredicateExpectation(predicate: none, object: count)
        XCTAssertEqual(XCTWaiter().wait(for: [cleared], timeout: 3), .completed, "Select none: “\(count.label)”")
        XCTAssertEqual(count.label, "0 selected", "Select none")
        for id in ["review.select.delete", "review.select.flag", "review.select.reject", "review.select.share", "review.select.compare"] {
            XCTAssertTrue(button(id).exists, "\(id) in the select bar")
        }
        button("review.select.done").tap()
        print("REVIEWSELECT justScope total \(all)")
        button("review.more").tap()
        button("review.searchFilter").tap()
        XCTAssertTrue(app.descendants(matching: .any)["review.filter.panel"].waitForExistence(timeout: 5), "search and filter panel")
        button("review.filter.marked.unmarked").tap()
        button("review.filter.close").tap()
        XCTAssertTrue(button("review.filtered").waitForExistence(timeout: 5), "Filtered: X of Y")
        print("REVIEWSELECT filtered line: \(button("review.filtered").label)")
        button("review.filtered.clear").tap()
        XCTAssertFalse(button("review.filtered").waitForExistence(timeout: 2), "✕ clears the filter")
    }

    /// Swipe left on the fitted photo shows the next one, swipe right the previous one; a swipe past the first photo stays
    /// put (operator 2026-12-26: "doesn't allow scrolling through photos in full size screen by swiping left or right").
    /// Starts on the first of two neighbouring photos in the grid: a video opens in the frame viewer, which has no fitted
    /// photo and no swipe by design (ReviewPhotoView, E11). The suite's video settings test leaves clips as the newest
    /// items, so cell 0 was a video and "photo shown fitted" failed every run (build 13, iPhone 12 2026-12-31 04:11: app
    /// log "video open BBF64C9F: 720x1280 … 1 of 699"). The cells' VoiceOver labels say "Photo N" or "Video N".
    func testSwipeBetweenPhotos() throws {
        try openReview()
        var kinds: [String] = []
        var i = 0
        while i < 40, cell(i).exists {
            kinds.append(cell(i).label.hasPrefix("Video") ? "video" : cell(i).label.hasPrefix("Photo") ? "photo" : "other: \(cell(i).label)")
            i += 1
        }
        let start = kinds.indices.dropLast().first { kinds[$0] == "photo" && kinds[$0 + 1] == "photo" }
        print("REVIEWSELECT swipe: grid cells \(kinds.count) on screen, videos at \(kinds.indices.filter { kinds[$0] == "video" }), "
              + "first two neighbouring photos at \(start.map { "\($0 + 1) and \($0 + 2)" } ?? "none")")
        let other = kinds.filter { $0.hasPrefix("other") }
        XCTAssertTrue(other.isEmpty, "every cell's label starts with Photo or Video: \(other.prefix(3))")
        let first = try XCTUnwrap(start, "two neighbouring justScope photos on screen in the grid (\(kinds))")
        cell(first).tap()
        let photo = app.images["review.image.fitted"]
        XCTAssertTrue(photo.waitForExistence(timeout: 15), "photo shown fitted (item \(first + 1), a photo)")
        // The photo number drawn in the bar's middle (review.position), not the navigation bar's identifier: the plain
        // title was not drawn at 320 pt with a four-digit total (17:05 run: identifier "2 of 1,135", no text), so a
        // look-up of any "N of " text could not tell a drawn number from a dropped one.
        // A toolbar item's identifier can land on a wrapper rather than the text (17:43 run: the app drew it 83 pt wide,
        // app.staticTexts["review.position"] found nothing), so: the identifier on any element, or a text in the
        // navigation bar starting "N of " — either drawn (width over 0).
        let position = app.descendants(matching: .any).matching(identifier: "review.position").firstMatch
        func shown(_ n: Int) -> Bool {
            let inBar = app.navigationBars.descendants(matching: .staticText)
                .matching(NSPredicate(format: "label BEGINSWITH %@", "\(n) of ")).firstMatch
            let end = Date().addingTimeInterval(10)
            while Date() < end {
                for e in [position, inBar] where e.exists && e.label.hasPrefix("\(n) of ") && e.frame.width >= 1 {
                    print("REVIEWSELECT swipe: photo number “\(e.label)” drawn \(Int(e.frame.width)) pt wide (\(e === position ? "review.position" : "navigation bar text"))")
                    return true
                }
                Thread.sleep(forTimeInterval: 0.25)
            }
            print("REVIEWSELECT swipe: photo number for \(n) not shown: review.position \(position.exists ? "“\(position.label)” \(position.frame)" : "absent"); "
                  + "navigation bar: \(app.navigationBars.firstMatch.debugDescription.prefix(1500))")
            return false
        }
        XCTAssertTrue(shown(first + 1), "photo \(first + 1) open")
        if first == 0 {
            photo.swipeRight()
            XCTAssertTrue(shown(1), "no photo before the first: still 1 of N")
        } else {
            print("REVIEWSELECT swipe: starts at item \(first + 1) (item 1 is a video or has no photo after it), so 'no photo before the first' is not checked this run")
        }
        XCTAssertTrue(app.buttons["review.next"].isEnabled, "Next enabled on photo \(first + 1)")
        photo.swipeLeft()
        XCTAssertTrue(shown(first + 2), "swipe left: next photo")
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 10), "next item shown fitted (a photo)")
        app.images["review.image.fitted"].swipeRight()
        XCTAssertTrue(shown(first + 1), "swipe right: previous photo")
        print("REVIEWSELECT swipe: \(first + 1) → \(first + 2) → \(first + 1) by swiping")
    }

    /// The photo number strip in Czech at the phone's width ("1 z 1 145"): shown, its text narrower than the screen and
    /// whole (build 13: the number moved from the bar's title, which was dropped at 320 pt, into a strip above the photo).
    /// The app logs the text's own width ("photo number shown: …, text N pt in a strip M pt (cs)").
    func testPhotoNumberStripCzech() throws {
        try openReview(language: "cs", locale: "cs_CZ")
        var i = 0
        while i < 40, cell(i).exists, !cell(i).label.hasPrefix("Fotka"), !cell(i).label.hasPrefix("Photo") { i += 1 }
        let first = cell(i).exists ? i : 0
        cell(first).tap()
        let position = app.descendants(matching: .any).matching(identifier: "review.position").firstMatch
        XCTAssertTrue(position.waitForExistence(timeout: 15), "photo number strip shown in Czech")
        let screen = app.windows.firstMatch.frame
        let label = position.label
        print("REVIEWSELECT czech: photo number “\(label)” at \(position.frame) on a \(Int(screen.width)) pt screen (item \(first + 1))")
        XCTAssertTrue(label.hasPrefix("\(first + 1) z "), "Czech photo number “N z M”: “\(label)”")
        XCTAssertGreaterThanOrEqual(position.frame.width, 1, "drawn")
        XCTAssertLessThanOrEqual(position.frame.maxX, screen.maxX + 0.5, "inside the screen")
        // The bar shows no second, cut-down copy of the number (run 20:10: a stray "1" beside the back button).
        let barTexts = app.navigationBars.firstMatch.staticTexts.allElementsBoundByIndex.map(\.label)
        print("REVIEWSELECT czech: navigation bar texts \(barTexts)")
        XCTAssertFalse(barTexts.contains { !$0.isEmpty && label.hasPrefix($0) }, "no copy of the photo number in the bar: \(barTexts)")
        Sweeps.keepScreenshot("review photo number in Czech")
    }

    func testDeleteSeveralTakesOnlyTheTwoJustTaken() throws {
        try openReview()
        let before = total()
        try takeTwoAndReopen(before: before)
        cell(0).press(forDuration: 0.8)
        cell(1).tap()
        XCTAssertEqual(app.staticTexts["review.select.count"].label, "2 selected", "the two newest ticked")
        try deleteSelectedTwo(before: before)
    }

    /// J1 (build 13): the same deletion, select mode entered from ⋯ → Select photos instead of the hold.
    func testSelectFromMenuDeletesTwoJustTaken() throws {
        try openReview()
        let before = total()
        try takeTwoAndReopen(before: before)
        button("review.more").tap()
        let item = button("review.selectPhotos")
        XCTAssertTrue(item.waitForExistence(timeout: 5), "⋯ → Select photos")
        item.tap()
        let count = app.staticTexts["review.select.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "select mode from the menu")
        XCTAssertEqual(count.label, "0 selected", "nothing ticked from the menu")
        cell(0).tap()
        cell(1).tap()
        XCTAssertEqual(count.label, "2 selected", "the two newest ticked by taps")
        try deleteSelectedTwo(before: before)
    }

    /// Takes two photos on the camera screen, reopens Review, and skips unless exactly those two arrived (newest first).
    private func takeTwoAndReopen(before: Int) throws {
        app.terminate()
        // Two photos on the camera screen, each counted by the strip (local.capturesEnded).
        let u = UserSimulation(role: .camera)
        try u.launch()
        // Single with the timer off, so each press is one photo that ends in a second or two (build 13 regression
        // 2026-12-31: the phone was left in Lucky Moon by an earlier test; the second Lucky run of 200 frames did not end
        // within 15 s and the test failed "photo 2 taken (captures ended 1 → 1)" on a correct app). The run's settings
        // restore puts the found mode back.
        let photoSide = u.app.buttons["photoVideoSwitch.photo"].firstMatch
        if photoSide.exists, !photoSide.isSelected { photoSide.tap(); u.pause(1) }
        if u.showTab("Shoot") {
            u.segment("Off", in: "5s")
            u.segment("Single", in: "Burst")
            print("REVIEWSELECT camera set to Single, timer off: mode now \(u.state()["cam.mode"] ?? "unknown")")
        }
        for i in 1...2 {
            let ended = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
            u.tap("Shutter")
            // A hot phone asks first ("Phone too hot – start anyway?", the preflight before Stack and other long
            // shots): answer it as a person would. Build 10 run 12 (iPhone 12 at thermal critical): unanswered, no
            // photo came and the test failed on a correct app.
            let anyway = u.app.buttons["Start anyway"].firstMatch
            if anyway.waitForExistence(timeout: 2) {
                print("REVIEWSELECT preflight asked before photo \(i): Start anyway")
                anyway.tap()
            }
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline, (Int(u.state()["local.capturesEnded"] ?? "") ?? -1) <= ended { u.pause(0.3) }
            let now = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
            XCTAssertGreaterThan(now, ended, "photo \(i) taken (captures ended \(ended) → \(now))")
        }
        u.pause(2)
        u.app.terminate()
        try openReview()
        let grown = total()
        print("REVIEWSELECT justScope total \(before) before, \(grown) after two photos")
        // Safety: delete only when exactly the two new photos are in this phone's albums (newest first).
        try XCTSkipUnless(grown == before + 2, "the two photos did not both arrive in this phone's justScope albums (\(before) → \(grown)); nothing deleted")
    }

    /// Deletes the two ticked photos through the app's confirmation and the system's; the total is back to `before`.
    private func deleteSelectedTwo(before: Int) throws {
        button("review.select.delete").tap()
        let confirm = button("review.select.deleteConfirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "the app's own confirmation")
        confirm.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let system = springboard.alerts.firstMatch
        if system.waitForExistence(timeout: 10) {
            system.buttons["Delete"].firstMatch.tap()
        } else if app.alerts.firstMatch.waitForExistence(timeout: 3) {
            app.alerts.firstMatch.buttons["Delete"].firstMatch.tap()
        } else {
            XCTFail("no system confirmation for deleting 2 photos")
        }
        Thread.sleep(forTimeInterval: 2)
        let after = total()
        XCTAssertEqual(after, before, "two deleted: the total is back to \(before) (got \(after))")
    }
}
#endif
