import StoreKitTest
import XCTest

/// Taps through the app like a player would. Every test leaves pictures.
final class TapTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    /// A failed test shows what was on the screen.
    override func record(_ issue: XCTIssue) {
        picture("failed-\(name.filter(\.isNumber))")
        print(app.debugDescription)
        super.record(issue)
    }
    private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "tap-" + name
        a.lifetime = .keepAlways
        add(a)
    }
    private func button(_ name: String, _ wait: TimeInterval = 8, line: UInt = #line) -> XCUIElement {
        let all = app.buttons.matching(identifier: name), first = all.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: wait), "There is no button “\(name)”", line: line)
        // The page behind a card may have a button with the same name.
        return all.count > 1 ? all.allElementsBoundByIndex.last { $0.isHittable } ?? first : first
    }
    private func closeCard() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        sleep(1)
    }
    /// Simulators on a busy computer lose a tap now and then, also in Apple's own
    /// screens. Tries again until it had an effect, and says so in the log.
    private func tap(_ element: XCUIElement, until done: () -> Bool, line: UInt = #line) {
        for turn in 1...4 {
            if turn < 4, element.exists { element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            let end = Date() + 6
            while Date() < end { if done() { return } else { usleep(300_000) } }
            print("LOST TAP \(turn) in line \(line)")
        }
        XCTFail("The tap had no effect", line: line)
    }
    private func text(_ begins: String, _ wait: TimeInterval = 8, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", begins)).firstMatch.waitForExistence(timeout: wait), "“\(begins)” is not on the screen", line: line)
    }
    /// The first start asks a few things. Later ones open the home screen.
    private func enter(_ input: String = "With my fingers") {
        if app.buttons["How it works"].waitForExistence(timeout: 12) {
            button("How it works").tap()
            picture("welcome-2")
            button("Next").tap()
            picture("welcome-3")
            button(input).tap()
        }
        _ = button("Play", 12)
        // What the first test chose is remembered.
        let other = input == "With my feet" ? "Fingers" : "Feet"
        if app.buttons[other].exists { app.buttons[other].tap() }
    }
    private func score() -> Int {
        let numbers = app.staticTexts.allElementsBoundByIndex.compactMap { Int($0.label.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "")) }
        return numbers.max() ?? 0
    }

    func test1TheTourWithFingers() {
        enter()
        // Nothing may zoom, however often someone taps.
        let before = button("Play").frame
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).doubleTap()
        app.pinch(withScale: 2, velocity: 2)
        XCTAssertEqual(button("Play").frame, before)
        button("Tour").tap()
        let stage = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stage 1, '")).firstMatch
        XCTAssertTrue(stage.waitForExistence(timeout: 8))
        stage.tap()
        text("Neon Street, stage 1")
        sleep(1)
        picture("stage")
        button("Play").tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(4)
        for i in 0..<14 { app.coordinate(withNormalizedOffset: CGVector(dx: i % 2 == 0 ? 0.25 : 0.75, dy: 0.75)).tap() }
        picture("fingers")
        button("Pause").tap()
        text("Paused")
        picture("paused")
        button("Keep going").tap()
        sleep(5)
        button("Pause").tap()
        button("Start over").tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(4)
        button("Pause").tap()
        button("Leave").tap()
        _ = button("Back")
        picture("left")
    }

    func test2TheCameraWithFeet() {
        enter("With my feet")
        button("Play").tap()
        text("One foot on each side", 20)
        // The drawn feet stand still, so nothing may be counted.
        sleep(6)
        text("One foot on each side")
        picture("ready")
        button("Front camera").tap()
        _ = button("Rear camera")
        button("Rear camera").tap()
        button("Start").tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(8)
        picture("feet")
        button("Pause").tap()
        button("Leave").tap()
        _ = button("Play")
    }

    func test3AVideoOfMyOwn() {
        enter()
        button("My music").tap()
        button("Add from a video").tap()
        let video = app.images.matching(NSPredicate(format: "label CONTAINS[c] 'video' OR identifier == 'PXGGridLayout-Info'")).firstMatch
        if !video.waitForExistence(timeout: 30) {
            picture("no-video")
            print(app.debugDescription)
            XCTFail("The video is not in the picker")
        }
        sleep(2)
        picture("picker")
        // The picker belongs to Photos, which reports its pictures as covered.
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        text("My video", 120)
        sleep(1)
        picture("own-video")
        playOwn()
    }

    func test4ASongOfMyOwn() {
        enter()
        button("My music").tap()
        button("Add a song").tap()
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS 'Kitchen' OR identifier CONTAINS 'Kitchen'")).firstMatch
        if !file.waitForExistence(timeout: 12) {
            picture("files-1")
            for name in ["Browse", "On My iPhone"] where app.buttons[name].firstMatch.waitForExistence(timeout: 5) || app.cells[name].firstMatch.exists || app.staticTexts[name].firstMatch.exists {
                let b = [app.buttons[name].firstMatch, app.cells[name].firstMatch, app.staticTexts[name].firstMatch].first { $0.exists && $0.isHittable }
                b?.tap()
                sleep(2)
                picture("files-\(name)")
            }
        }
        if !file.waitForExistence(timeout: 8) {
            print(app.debugDescription)
            XCTFail("The song is not in the picker")
        }
        tap(file) { !file.exists }
        // The name stands inside of the file.
        text("Picnic Mix", 120)
        sleep(1)
        picture("own-song")
        playOwn()
    }
    private func playOwn() {
        button("Play").tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(9)
        picture("own-play-\(name.contains("Video") ? "video" : "song")")
        button("Pause").tap()
        button("Leave").tap()
        _ = button("Back")
        picture("own-list")
    }

    /// The app plays a whole stage by itself, then the next one is offered.
    func test6TheNextStage() {
        enter()
        app.terminate()
        app.launchArguments = ["-robot"]
        app.launch()
        button("Play", 15).tap()
        let next = app.buttons["Next stage"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 260))
        sleep(4)
        picture("stage-results")
        tap(next) { !next.exists }
        text("Neon Street, stage 2")
        sleep(1)
        picture("next-stage")
        button("Play").tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(4)
        button("Pause").tap()
        button("Leave").tap()
        button("Tour").tap()
        sleep(1)
        picture("tour-after")
    }

    /// Nobody steps, so the song is lost. Then it goes on, and is lost again.
    func test7LosingAndGoingOn() throws {
        let config = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Config/StepSync.storekit").standardizedFileURL
        let shop = try SKTestSession(contentsOf: config)
        shop.disableDialogs = true
        shop.clearTransactions()
        enter()
        app.terminate()
        app.launchArguments = ["-patient"]
        app.launch()
        button("Play", 15).tap()
        let no = app.buttons["Not now"].firstMatch, pause = app.buttons["Pause"].firstMatch
        XCTAssertTrue(no.waitForExistence(timeout: 100))
        picture("lost")
        let paid = app.buttons["Continue for $2.99"].firstMatch, free = app.buttons["Free continue"].firstMatch
        print("LOST OFFER paid \(paid.exists), free \(free.exists)")
        (paid.exists ? paid : free).tap()
        // The test shop of the simulator sometimes needs long on a busy Mac.
        let start = Date()
        XCTAssertTrue(pause.waitForExistence(timeout: 90))
        print("LOST SHOP answered after \(Int(-start.timeIntervalSinceNow)) s")
        sleep(5)
        picture("went-on")
        // The free one of today is used, so only a paid one is offered again.
        let again = app.buttons["Again"].firstMatch, end = Date() + 100
        while !again.exists, Date() < end { if no.exists, no.isHittable { no.tap() } else { usleep(400_000) } }
        XCTAssertTrue(again.exists)
        text("Failed")
        sleep(1)
        picture("lost-results")
        button("Done").tap()
        _ = button("Play")
    }

    /// The shop does not answer, and still nobody is stuck.
    func test8AShopThatHangs() {
        app.launchArguments = ["-robot", "-patient", "-open", "lose"]
        app.launch()
        let buy = app.buttons["Continue for $2.99"].firstMatch, no = app.buttons["Not now"].firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 100))
        buy.tap()
        sleep(2)
        XCTAssertFalse(no.isEnabled)
        let end = Date() + 15
        while !no.isEnabled, Date() < end { usleep(300_000) }
        picture("shop-hangs")
        no.tap()
        XCTAssertTrue(app.buttons["Again"].firstMatch.waitForExistence(timeout: 15))
    }

    func test5EverythingElse() {
        enter()
        // The arrows turn to other songs, and every song says how demanding it is.
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'BPM' AND label CONTAINS 'Difficulty'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        let before = card.label
        button("Next song").tap()
        sleep(1)
        XCTAssertNotEqual(card.label, before)
        button("Previous song").tap()
        sleep(1)
        XCTAssertEqual(card.label, before)
        button("Songs").tap()
        button("Difficulty 4 of 4").tap()
        sleep(1)
        picture("difficulty")
        button("All difficulties").tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("creo\n")
        text("Creo", 8)
        picture("search")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Creo'")).firstMatch.tap()
        button("Hard").tap()
        text("Quick feet")
        sleep(1)
        picture("song")
        closeCard()
        button("Back").tap()

        button("Shoes").tap()
        button("Red Court, locked").tap()
        text("Red Court")
        sleep(1)
        picture("locked-shoes")
        button("Done").tap()

        button("Settings").tap()
        text("Settings")
        for _ in 0..<2 { button(app.buttons["On"].exists ? "On" : "Off").tap() }
        app.swipeUp()
        sleep(1)
        picture("settings-end")
        button("Music credits").tap()
        text("Every song is by")
        button("Back").tap()
        button("Done").tap()

        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Daily song'")).firstMatch.tap()
        text("Today’s daily song")
        sleep(1)
        picture("daily")
        closeCard()
        _ = button("Play")
    }
}
