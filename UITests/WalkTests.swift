import XCTest

/// Goes through the app as a person does.
class AppCase: XCTestCase {
    let app = XCUIApplication()

    func open(_ arguments: [String]) {
        continueAfterFailure = false
        app.launchArguments = arguments
        // With Safari closed, so the status bar shows no way back to it.
        for other in [XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), app] where other.state != .notRunning {
            other.terminate()
            _ = other.wait(for: .notRunning, timeout: 15)
        }
        sleep(1)
        app.launch()
    }

    func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// What was on the screen when a step failed.
    override func record(_ issue: XCTIssue) {
        keep("failed-\(name.filter(\.isLetter).suffix(24))")
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "failed-tree"
        tree.lifetime = .keepAlways
        add(tree)
        super.record(issue)
    }

    /// A row or button by words in it, scrolled to where needed.
    func row(_ words: String, scrolls: Int = 8) -> XCUIElement {
        let says = NSPredicate(format: "label CONTAINS[c] %@", words)
        let found = app.descendants(matching: .any).matching(says).firstMatch
        for _ in 0..<scrolls where !(found.waitForExistence(timeout: 3) && found.isHittable) { app.swipeUp(velocity: .slow) }
        return found
    }

    /// A first open to the seller's price on glpcompare.co. `pace` holds each screen for the recording.
    func firstOpenToSeller(pace: UInt32 = 0, pictures: Bool = true) {
        func see(_ name: String) { sleep(pace); if pictures { keep(name) } }
        XCTAssertTrue(app.staticTexts["Know what your next refill costs"].waitForExistence(timeout: 30))
        see("01-welcome")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Compounded tirzepatide'")).firstMatch.tap()
        let dose = app.buttons["10 mg a week"]
        XCTAssertTrue(dose.waitForExistence(timeout: 10))
        see("02-dose")
        dose.tap()
        let find = app.searchFields.firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 10))
        find.tap()
        find.typeText("Texas")
        see("03-state")
        app.buttons["Texas"].firstMatch.tap()
        let price = app.textFields.firstMatch
        XCTAssertTrue(price.waitForExistence(timeout: 10))
        price.tap()
        price.typeText("299")
        see("04-refill")
        app.buttons["See my prices"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 8) { sleep(pace); allow.tap() }
        XCTAssertTrue(app.staticTexts["Lowest today"].waitForExistence(timeout: 15) || app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Lowest today'")).firstMatch.exists)
        see("05-home")
        let first = app.cells.buttons.containing(NSPredicate(format: "label CONTAINS '30 days'")).firstMatch
        (first.exists ? first : app.cells.containing(NSPredicate(format: "label CONTAINS '30 days'")).firstMatch).tap()
        let go = app.buttons["See this offer"]
        XCTAssertTrue(go.waitForExistence(timeout: 10), "the lowest price has no way to its seller")
        see("06-offer")
        go.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 25))
        let onward = safari.links.matching(NSPredicate(format: "label CONTAINS 'Continue to' OR label CONTAINS 'opens in a new tab'")).firstMatch
        _ = onward.waitForExistence(timeout: 100)
        sleep(pace)
        keep("07-browser")
        // The seller's own tracked link is a person's to press, never a robot's.
        XCTAssertTrue(onward.exists, "glpcompare.co did not show the way on to the seller")
    }
}

final class WalkTests: AppCase {
    func testFirstOpenToSeller() {
        open(["-fresh", "-rehearsal"])
        firstOpenToSeller()
    }

    func testCompareSpendAndSettings() {
        open(["-demo"])
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 30))
        keep("10-home")
        row("See all").tap()
        XCTAssertTrue(app.buttons["Month to month"].waitForExistence(timeout: 10))
        keep("11-all")
        app.buttons["Month to month"].tap()
        keep("12-monthly")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["Compare"].tap()
        XCTAssertTrue(app.navigationBars["Compare"].waitForExistence(timeout: 10))
        keep("13-compare")
        let menu = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Compounded tirzepatide'")).firstMatch
        if menu.exists { menu.tap() } else { app.staticTexts["Medicine"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        XCTAssertTrue(app.buttons["Wegovy"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Wegovy"].firstMatch.tap()
        sleep(1)
        keep("14-wegovy")
        app.swipeUp()
        keep("15-wegovy-list")
        app.swipeUp()
        keep("15b-wegovy-rest")

        app.tabBars.buttons["Spending"].tap()
        XCTAssertTrue(app.navigationBars["Spending"].waitForExistence(timeout: 10))
        keep("16-spending")
        app.buttons["Add a refill"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Add a refill"].waitForExistence(timeout: 10))
        keep("17-log")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Spending"].waitForExistence(timeout: 10))
        keep("18-logged")
        row("Export for HSA or FSA").tap()
        sleep(3)
        keep("19-export")
        app.terminate()

        open(["-demo", "-tab", "settings"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 20))
        keep("20-settings")
        row("My medicine").tap()
        XCTAssertTrue(app.navigationBars["My medicine"].waitForExistence(timeout: 10))
        keep("21-edit")
        app.buttons["Cancel"].tap()
        row("Delete my data").tap()
        sleep(2)
        keep("22-delete")
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete my data'")).allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(confirm, "nothing to confirm the deletion with")
        confirm?.tap()
        XCTAssertTrue(app.staticTexts["Know what your next refill costs"].waitForExistence(timeout: 10))
    }

    func testSellerWithoutALink() {
        open(["-demo", "-medicine", "wegovy-injection", "-dose", "2.4"])
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 30))
        keep("30-wegovy-home")
        row("NovoCare").tap()
        XCTAssertTrue(app.buttons["See your options"].waitForExistence(timeout: 10))
        keep("31-unlinked")
        app.buttons["See your options"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'best options'")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        keep("32-options")
    }
}

/// Every main screen as a phone set otherwise shows it: at night (testDark), and with the largest ordinary reading size (testLarge). steps.sh sets the phone.
final class LookTests: AppCase {
    func testDark() { screens("dark") }
    func testLarge() { screens("large") }

    private func screens(_ look: String) {
        open(["-fresh", "-rehearsal"])
        XCTAssertTrue(app.staticTexts["Know what your next refill costs"].waitForExistence(timeout: 30))
        sleep(1)
        keep("\(look)-1-welcome")
        app.terminate()
        open(["-demo"])
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 30))
        sleep(1)
        keep("\(look)-2-home")
        let first = app.cells.buttons.containing(NSPredicate(format: "label CONTAINS '30 days'")).firstMatch
        for _ in 0..<4 where !(first.waitForExistence(timeout: 2) && first.isHittable) { app.swipeUp(velocity: .slow) }
        first.tap()
        XCTAssertTrue(app.buttons["I buy here"].waitForExistence(timeout: 10), "a tap on a seller did not open its price")
        sleep(1)
        keep("\(look)-3-offer")
        app.swipeUp()
        sleep(1)
        keep("\(look)-4-offer-rest")
        app.terminate()
        for tab in ["compare", "spending", "settings"] {
            open(["-demo", "-tab", tab])
            sleep(3)
            XCTAssertEqual(app.state, .runningForeground, "the app left the screen on \(tab)")
            keep("\(look)-\(tab)")
            app.terminate()
        }
    }
}

/// The App Store's pictures, taken with the example person.
final class StoreTests: AppCase {
    func testPictures() {
        open(["-demo"])
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 30))
        sleep(3)
        keep("shot1")
        row("See all").tap()
        sleep(2)
        keep("shot2")
        app.cells.containing(NSPredicate(format: "label CONTAINS '30 days'")).firstMatch.tap()
        sleep(2)
        keep("shot3")
        app.terminate()
        for (i, tab) in ["compare", "spending", "settings"].enumerated() {
            open(["-demo", "-tab", tab])
            sleep(4)
            XCTAssertEqual(app.state, .runningForeground, "the app left the screen on \(tab)")
            keep("shot\(i + 4)")
            app.terminate()
        }
    }
}

/// The recording for the review desk: a first open that ends at a seller, at a person's pace.
final class FilmTests: AppCase {
    func testFilm() {
        open(["-fresh", "-rehearsal"])
        firstOpenToSeller(pace: 2, pictures: false)
        app.activate()
        sleep(2)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
        app.swipeUp(velocity: .slow)
        sleep(2)
        for tab in ["Compare", "Spending", "Settings"] {
            app.tabBars.buttons[tab].tap()
            sleep(3)
        }
    }
}

/// A reminder as a person meets it: set in the app, delivered by the phone with the app closed, tapped, and today's prices on the screen.
/// steps.sh gives the phone a time zone where it is just before ten, the hour reminders come at. A new plan's refill is 14 days away, so
/// "14 days before" is today.
final class ReminderTests: AppCase {
    func testReminderToPrices() {
        open(["-fresh", "-rehearsal"])
        XCTAssertTrue(app.staticTexts["Know what your next refill costs"].waitForExistence(timeout: 30))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Compounded tirzepatide'")).firstMatch.tap()
        let dose = app.buttons["10 mg a week"]
        XCTAssertTrue(dose.waitForExistence(timeout: 10))
        dose.tap()
        let find = app.searchFields.firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 10))
        find.tap()
        find.typeText("Texas")
        app.buttons["Texas"].firstMatch.tap()
        XCTAssertTrue(app.buttons["See my prices"].waitForExistence(timeout: 10))
        app.buttons["See my prices"].tap()
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = phone.buttons["Allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20), "the phone did not ask to allow reminders")
        allow.tap()
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Settings"].tap()
        let before = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'How long before'")).firstMatch
        XCTAssertTrue(before.waitForExistence(timeout: 10), "reminders are not on after setup")
        before.tap()
        XCTAssertTrue(app.buttons["14 days"].waitForExistence(timeout: 10))
        app.buttons["14 days"].tap()
        sleep(2)
        keep("40-settings")
        XCTAssertLessThan(Calendar.current.component(.hour, from: Date()), 10, "ten o'clock passed before the reminder was set")
        app.terminate()

        // Over the home screen for a few seconds, and afterwards in the list a pull from the top shows.
        let note = phone.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Your refill is due in 14 days'")).firstMatch
        let end = Date().addingTimeInterval(TimeInterval((60 - Calendar.current.component(.minute, from: Date())) * 60 + 45))
        var came = false
        while !came && Date() < end { came = note.waitForExistence(timeout: 5) }
        XCTAssertTrue(came, "no reminder came")
        // The banner stays a few seconds, so it is tapped where it stands before anything else is looked at.
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.095)).tap()
        if !app.wait(for: .runningForeground, timeout: 20) {
            keep("41-missed")
            phone.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.0)).press(forDuration: 0.1, thenDragTo: phone.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.8)))
            XCTAssertTrue(note.waitForExistence(timeout: 20), "the reminder is not in the phone's list")
            keep("41-list")
            note.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "the reminder did not open the app")
        XCTAssertTrue(app.navigationBars["Your refill"].waitForExistence(timeout: 30), "the reminder did not open the refill screen")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Refill in 14 days'")).firstMatch.waitForExistence(timeout: 10))
        sleep(3)
        keep("42-opened")
        let first = app.cells.buttons.containing(NSPredicate(format: "label CONTAINS '30 days'")).firstMatch
        for _ in 0..<4 where !(first.waitForExistence(timeout: 2) && first.isHittable) { app.swipeUp(velocity: .slow) }
        first.tap()
        XCTAssertTrue(app.buttons["See this offer"].waitForExistence(timeout: 10), "the lowest price has no way to its seller")
        keep("43-offer")
    }
}
