//
// File: DigiScopeUITests/ReviewModuleTests.swift
// Description: Simulator UI tests of the review and editing module (DigiScope/Review/), opened with
//              -diagReviewModule YES on a disposable simulator holding the synthetic photos from
//              Tools/ReviewMeasurements/MakeTestPhotos (photo 1, the newest, carries a setup record and GPS).
//              Run by Tools/ReviewMeasurements/review-ui-simulator.sh, which creates the simulators, grants
//              Photos access, adds the photos and deletes the simulators afterwards.
//              On an iPhone every test pins the screen to 320 x 693 pt (a Display Zoom iPhone 12) and checks
//              that every control it uses lies inside that frame. Lines "REVIEWUI <test> PASS|FAIL" are printed.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review bar): the
//              source row is a FitSegments row; testTopFitsAt320InEveryState (no overlaps, browsing and comparing)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//              iphone-review-hold): select mode by long-press replaces the Compare button; testSelectAndFilter
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a5c95f3297497ca6c, E8): Stretch fits 320 x 693 pt in English and Czech and saves a copy
//

#if targetEnvironment(simulator)
import XCTest

final class ReviewModuleTests: XCTestCase {
    private let app = XCUIApplication()
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// The pinned frame on an iPhone (centred in the window), or the whole window on an iPad.
    private var frame: CGRect = .zero

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-diagCapture", "YES", "-diagReviewModule", "YES"]
        if !isPad { app.launchArguments += ["-diagReviewFrame", "320x693"] }
        app.launch()
        let window = app.windows.firstMatch.frame
        frame = isPad ? window : CGRect(x: window.midX - 160, y: window.midY - 346.5, width: 320, height: 693)
        // The system asks for full Photos access on first use (simctl's privacy grant does not answer it on
        // iOS 26, measured 2026-12-14); answer as a user would.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        // "Recent" (the last 24 h) holds exactly the four test photos; the simulator's own samples are older.
        XCTAssertTrue(app.buttons["Recent"].waitForExistence(timeout: 15), "source picker")
        app.buttons["Recent"].tap()
        XCTAssertTrue(cell(0).waitForExistence(timeout: 15), "first photo in the grid")
        if !isPad {
            // The pinned frame as the app laid it out (centred in the safe area, not the window).
            let pinned = app.descendants(matching: .any)["review.testFrame"].firstMatch
            XCTAssertTrue(pinned.waitForExistence(timeout: 5), "pinned 320 x 693 frame")
            frame = pinned.frame
            XCTAssertEqual(frame.width, 320, accuracy: 0.5)
            XCTAssertEqual(frame.height, 693, accuracy: 0.5)
        }
    }

    override func tearDown() {
        // failureCount is final here; hasSucceeded is not yet (it read false for a passing test, 2026-12-14).
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("REVIEWUI \(name) \(ok ? "PASS" : "FAIL")")
        app.terminate()
    }

    private func cell(_ i: Int) -> XCUIElement { app.buttons["review.cell.\(i)"] }
    private func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }

    /// The control exists, can be tapped, and lies wholly inside the pinned frame (1 pt rounding allowed).
    private func assertInside(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 10), "\(what) exists", file: file, line: line)
        XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(e.frame), "\(what) \(e.frame) inside \(frame)", file: file, line: line)
    }

    /// Zero as the editor shows it, with either decimal mark ("0.00 EV" or "0,00 EV").
    private func isZero(_ label: String) -> Bool { label.hasPrefix("0.00") || label.hasPrefix("0,00") }

    private func openPhoto(_ i: Int) {
        cell(i).tap()
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 15), "photo shown fitted")
    }

    /// The top's items must not overlap one another (operator 2026-12-25, 320 pt: "the tabs seem to overlap").
    private func assertNoOverlap(_ ids: [String], _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        let items = ids.map { app.descendants(matching: .any)[$0].firstMatch }.filter(\.exists)
        for i in items.indices { for j in items.indices where j > i {
            let o = items[i].frame.intersection(items[j].frame)
            XCTAssertTrue(o.isNull || o.width <= 0.5 || o.height <= 0.5,
                          "\(state): \(items[i].identifier) \(items[i].frame) overlaps \(items[j].identifier) \(items[j].frame)", file: file, line: line)
        } }
    }

    func testTopFitsAt320InEveryState() {
        // The source row (a FitSegments row since 2026-12-25): inside the frame, each name fitting ("fit=yes").
        let row = app.segmentRow("review.source")
        assertInside(row, "source row")
        for name in ["Recent", "justScope", "All"] { assertInside(row.buttons[name].firstMatch, "source \(name)") }
        let fit = app.descendants(matching: .any)["review.source.fit"].firstMatch
        if fit.waitForExistence(timeout: 5) { XCTAssertEqual(fit.label, "fit=yes", "source names fit") }
        let top = ["review.close", "review.quickCheck", "review.select.all", "review.select.done", "review.more", "review.source"]
        assertNoOverlap(top, "browsing")
        // Select mode (long-press, 2026-12-25): Select all / Done in the top, the bar below; nothing overlaps.
        cell(0).press(forDuration: 0.8)
        XCTAssertTrue(button("review.select.done").waitForExistence(timeout: 5), "select mode by long-press")
        assertInside(button("review.select.all"), "Select all")
        assertInside(button("review.select.done"), "Done")
        assertNoOverlap(top, "selecting")
        for id in ["review.select.delete", "review.select.flag", "review.select.reject", "review.select.share", "review.select.compare"] {
            assertInside(button(id), id)
        }
        button("review.select.done").tap()
    }

    func testSelectAndFilter() {
        // Select: long-press ticks the first; Select all; Select none; Done.
        cell(0).press(forDuration: 0.8)
        XCTAssertTrue(app.staticTexts["review.select.count"].waitForExistence(timeout: 5), "N selected")
        button("review.select.all").tap()
        XCTAssertTrue(button("review.select.compare").isEnabled, "the 4 test photos all selected: Compare takes 2–4")
        button("review.select.all").tap()   // now "Select none"
        cell(1).tap(); cell(2).tap()
        XCTAssertTrue(button("review.select.compare").isEnabled, "two ticked: Compare")
        button("review.select.done").tap()
        // Filter: ⋯ → Search and filter…, Marked: Unmarked, the filtered line, ✕ clears.
        button("review.more").tap()
        button("review.searchFilter").tap()
        XCTAssertTrue(app.descendants(matching: .any)["review.filter.panel"].waitForExistence(timeout: 5), "panel")
        button("review.filter.marked.unmarked").tap()
        button("review.filter.close").tap()
        XCTAssertTrue(button("review.filtered").waitForExistence(timeout: 5), "Filtered: X of Y")
        assertInside(button("review.filtered.clear"), "clear filter")
        button("review.filtered.clear").tap()
        XCTAssertFalse(button("review.filtered").exists, "no filter: no line")
    }

    /// ⋯ → Select photos (J1, build 13): first in the menu, select mode with nothing ticked, taps tick, Done ends it.
    func testSelectFromMenu() {
        button("review.more").tap()
        let item = button("review.selectPhotos")
        XCTAssertTrue(item.waitForExistence(timeout: 5), "⋯ → Select photos")
        item.tap()
        let count = app.staticTexts["review.select.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "select mode from the menu")
        XCTAssertEqual(count.label, "0 selected", "nothing ticked yet")
        cell(0).tap(); cell(1).tap()
        XCTAssertEqual(count.label, "2 selected", "two taps tick two")
        XCTAssertTrue(button("review.select.delete").isEnabled, "Delete offered for the two")
        button("review.select.done").tap()
        XCTAssertFalse(count.waitForExistence(timeout: 1.5), "Done leaves select mode")
    }

    func testBrowseZoomFlagRejectAndInfo() {
        assertInside(app.segmentRow("review.source"), "source row")
        assertInside(cell(0), "first grid cell")
        openPhoto(0)
        for id in ["review.previous", "review.flag", "review.reject", "review.info", "review.delete", "review.next",
                   "review.zoom100", "review.edit"] {
            assertInside(button(id), id)
        }
        // 100 %: the full-size photo in a scroll view.
        button("review.zoom100").tap()
        XCTAssertTrue(app.scrollViews["review.image.full"].waitForExistence(timeout: 20), "100 % view")
        // A photo smaller than the space sits in the middle, not in a corner (2026-12-26: it sat hundreds of points off,
        // in the bottom-right corner). 4 pt allows for the bottom bar's inset (measured 2.2 pt on the iPhone 16e).
        let view = app.scrollViews["review.image.full"].frame
        let photo = app.images["review.image.full.photo"].frame
        if photo.width < view.width {
            XCTAssertEqual(photo.midX, view.midX, accuracy: 4, "small photo centred across at 100 %")
        }
        if photo.height < view.height {
            XCTAssertEqual(photo.midY, view.midY, accuracy: 4, "small photo centred down at 100 %")
        }
        app.scrollViews["review.image.full"].swipeLeft()
        button("review.zoom100").tap()
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 15), "back to fitted")
        // Flag (Photos' Favourite) and back.
        button("review.flag").tap()
        XCTAssertTrue(app.buttons["Unflag"].waitForExistence(timeout: 10), "flagged")
        button("review.flag").tap()
        XCTAssertTrue(app.buttons["Flag"].waitForExistence(timeout: 10), "unflagged")
        // Reject and keep.
        button("review.reject").tap()
        XCTAssertTrue(app.buttons["Keep"].waitForExistence(timeout: 5), "rejected")
        button("review.reject").tap()
        XCTAssertTrue(app.buttons["Reject"].waitForExistence(timeout: 5), "kept")
        // Next and previous.
        button("review.next").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '2 of '")).firstMatch.waitForExistence(timeout: 10), "next photo")
        button("review.previous").tap()
        // Swipe left and right on the fitted photo (operator 2026-12-26).
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 of '")).firstMatch.waitForExistence(timeout: 10), "back to photo 1")
        app.images["review.image.fitted"].swipeLeft()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '2 of '")).firstMatch.waitForExistence(timeout: 10), "swipe left: next photo")
        app.images["review.image.fitted"].swipeRight()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 of '")).firstMatch.waitForExistence(timeout: 10), "swipe right: previous photo")
        // Info: photo 1 carries the setup record and a location.
        button("review.info").tap()
        XCTAssertTrue(app.staticTexts["Setup record"].waitForExistence(timeout: 10) || app.staticTexts["SETUP RECORD"].exists, "setup section")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'justScope'")).firstMatch.waitForExistence(timeout: 10),
                      "setup record caption shown")
        // Rows read as one element, "Position, 38.69083, -9.21667"; below 16 setup fields, so scroll to it.
        // The position in the phone's number format: "38.69083, -9.21667", or "38,69083; -9,21667" where the decimal
        // mark is a comma (the simulator takes the Mac's region; Czechia showed "38,69083, -9,21667", unreadable).
        let positionText = NSPredicate(format: "label CONTAINS '38.69083, -9.21667' OR label CONTAINS '38,69083; -9,21667'")
        let position = app.staticTexts.matching(positionText).firstMatch
        // The Info list itself: on the iPad the sheet is page-sized and the photo grid behind it is a list too.
        let infoList = app.collectionViews["review.info.list"].exists ? app.collectionViews["review.info.list"] : app.collectionViews.firstMatch
        // Up to 20 swipes: the setup record grew (scope aim, photo names), so 8 no longer reached the location section.
        for _ in 0..<20 where !position.exists { infoList.swipeUp() }
        XCTAssertTrue(position.waitForExistence(timeout: 10), "location shown, its two numbers readable in this region")
        button("review.info.done").tap()
    }

    func testEditExposureSaveReopenAndRevert() {
        openPhoto(1)
        button("review.edit").tap()
        let exposure = app.sliders["edit.exposure"]
        XCTAssertTrue(exposure.waitForExistence(timeout: 15), "exposure slider")
        XCTAssertTrue(app.images["edit.preview"].waitForExistence(timeout: 15), "preview")
        assertInside(exposure, "exposure slider")
        assertInside(button("edit.save"), "Save")
        assertInside(button("edit.cancel"), "Cancel")
        exposure.adjust(toNormalizedSliderPosition: 0.75)
        let value = app.staticTexts["edit.exposure.value"]
        // The label follows the slider a moment later; move it again once if the first drag didn't register.
        var deadline = Date().addingTimeInterval(3)
        while isZero(value.label) && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        if isZero(value.label) { exposure.adjust(toNormalizedSliderPosition: 0.8) }
        deadline = Date().addingTimeInterval(3)
        while isZero(value.label) && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertFalse(isZero(value.label), "exposure moved: \(value.label)")
        let saved = value.label
        button("edit.save").tap()
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 30), "back from save")
        // Reopen: the saved edit comes back from Photos' adjustment data.
        button("review.edit").tap()
        XCTAssertTrue(app.staticTexts["edit.exposure.value"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["edit.exposure.value"].label, saved, "saved exposure reopened")
        // Info shows the photo as edited.
        button("edit.cancel").tap()
        button("review.info").tap()
        let edited = app.staticTexts["review.info.edited"]
        XCTAssertTrue(edited.waitForExistence(timeout: 10), "Edited row")
        XCTAssertTrue(edited.label.hasSuffix("Yes"), "Edited: Yes (\(edited.label))") // row reads "Edited, Yes"
        button("review.info.done").tap()
        // Revert to the original.
        button("review.edit").tap()
        let revert = button("edit.revert")
        // The controls are a lazy list: the last row exists only once scrolled into view.
        XCTAssertTrue(app.sliders["edit.exposure"].waitForExistence(timeout: 15))
        for _ in 0..<8 where !(revert.exists && revert.isHittable) { app.collectionViews.firstMatch.swipeUp() }
        assertInside(revert, "Revert to Original")
        revert.tap()
        XCTAssertTrue(button("edit.revertConfirm").waitForExistence(timeout: 5), "revert confirmation")
        button("edit.revertConfirm").tap()
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 30), "back from revert")
        button("review.edit").tap()
        XCTAssertTrue(app.staticTexts["edit.exposure.value"].waitForExistence(timeout: 15))
        XCTAssertTrue(isZero(app.staticTexts["edit.exposure.value"].label), "reverted: \(app.staticTexts["edit.exposure.value"].label)")
        button("edit.cancel").tap()
    }

    func testCompareTwoPhotos() {
        cell(0).press(forDuration: 0.8)
        cell(2).tap()
        button("review.select.compare").tap()
        let a = app.descendants(matching: .any)["review.compare.0"], b = app.descendants(matching: .any)["review.compare.1"]
        XCTAssertTrue(a.waitForExistence(timeout: 15) && b.waitForExistence(timeout: 15), "both photos shown")
        assertInside(a, "left/top photo")
        assertInside(b, "right/bottom photo")
        XCTAssertFalse(a.frame.intersects(b.frame), "photos do not overlap")
        if !isPad { XCTAssertLessThan(a.frame.maxY, b.frame.minY + 3, "stacked on a phone") }
        button("review.zoom100").tap()
        // Both photos at 100 %: two scroll views (their identifiers give way to the compare containers').
        let deadline = Date().addingTimeInterval(20)
        while app.scrollViews.count < 2 && Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertGreaterThanOrEqual(app.scrollViews.count, 2, "100 % in compare: both photos scrollable")
    }

    /// Runs last (alphabetical): deletes the oldest photo through the system's own confirmation.
    /// Stretch (E8, Design/Stretch.md) on the Stack photo (photo 1 carries a setup record with mode Stack): the wand
    /// button is offered, the screen opens with Auto applied, every control lies inside 320 x 693 pt, and Save as copy
    /// adds a new photo while the original stays. Runs after the delete test (one photo fewer, photo 1 still first).
    func testZZStretchFitsAndSavesACopy() {
        let before = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'review.cell.'")).count
        openPhoto(0)
        assertStretchScreenFits(language: "English")
        XCTAssertTrue(app.staticTexts["stretch.source"].label.contains("8-bit"), "source line: \(app.staticTexts["stretch.source"].label)")
        // Auto has moved the midtones from 0.5 (the synthetic photo is not a flat 0.5 grey).
        let mid = app.staticTexts["stretch.mid.value"].label
        XCTAssertFalse(mid.hasPrefix("0.500") || mid.hasPrefix("0,500"), "Auto applied on open: midtones \(mid)")
        button("stretch.save").tap()
        XCTAssertTrue(app.images["review.image.fitted"].waitForExistence(timeout: 60), "back from Save as copy")
        if app.navigationBars.buttons["Review"].exists { app.navigationBars.buttons["Review"].tap() }
        let deadline = Date().addingTimeInterval(15)
        var after = before
        while Date() < deadline {
            after = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'review.cell.'")).count
            if after == before + 1 { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(after, before + 1, "one photo more after Save as copy (the original kept)")
    }

    /// The same screen in Czech (Roztažení jasu): every control inside 320 x 693 pt.
    func testZZStretchFitsInCzech() {
        app.terminate()
        app.launchArguments += ["-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"]
        app.launch()
        let row = app.segmentRow("review.source")
        XCTAssertTrue(row.waitForExistence(timeout: 15), "source row (Czech)")
        row.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(cell(0).waitForExistence(timeout: 15), "first photo in the grid (Czech)")
        if !isPad {
            let pinned = app.descendants(matching: .any)["review.testFrame"].firstMatch
            XCTAssertTrue(pinned.waitForExistence(timeout: 5), "pinned 320 x 693 frame (Czech)")
            frame = pinned.frame
        }
        openPhoto(0)
        assertStretchScreenFits(language: "Czech")
        XCTAssertTrue(app.staticTexts["stretch.source"].label.contains("8 bitů"), "Czech source line: \(app.staticTexts["stretch.source"].label)")
        button("stretch.cancel").tap()
    }

    /// Opens Stretch from the shown photo and checks every control lies inside the frame (scrolling the list).
    private func assertStretchScreenFits(language: String, file: StaticString = #filePath, line: UInt = #line) {
        assertInside(button("review.stretch"), "Stretch button (\(language))", file: file, line: line)
        button("review.stretch").tap()
        XCTAssertTrue(app.images["stretch.preview"].waitForExistence(timeout: 30), "stretch preview (\(language))", file: file, line: line)
        assertInside(button("stretch.save"), "Save as copy (\(language))", file: file, line: line)
        assertInside(button("stretch.cancel"), "Cancel (\(language))", file: file, line: line)
        assertInside(app.staticTexts["stretch.source"], "source line (\(language))", file: file, line: line)
        for id in ["stretch.black", "stretch.mid", "stretch.white", "stretch.flatten"] {
            let slider = app.sliders[id]
            for _ in 0..<6 where !(slider.exists && slider.isHittable) { app.collectionViews.firstMatch.swipeUp() }
            assertInside(slider, "\(id) (\(language))", file: file, line: line)
        }
        for id in ["stretch.auto", "stretch.reset"] {
            let b = button(id)
            for _ in 0..<6 where !(b.exists && b.isHittable) { app.collectionViews.firstMatch.swipeUp() }
            assertInside(b, "\(id) (\(language))", file: file, line: line)
        }
        for _ in 0..<6 { app.collectionViews.firstMatch.swipeDown() }
    }

    func testZDeleteWithSystemConfirmation() {
        let before = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'review.cell.'")).count
        openPhoto(before - 1)
        button("review.delete").tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch : app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10) || springboard.alerts.firstMatch.waitForExistence(timeout: 5), "system confirmation")
        let confirm = springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch.buttons["Delete"] : app.alerts.firstMatch.buttons["Delete"]
        confirm.tap()
        let deadline = Date().addingTimeInterval(15)
        var after = before
        while Date() < deadline {
            if app.navigationBars.buttons["Review"].exists { app.navigationBars.buttons["Review"].tap() }
            after = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'review.cell.'")).count
            if after == before - 1 { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(after, before - 1, "one photo fewer after delete")
    }
}
#endif
