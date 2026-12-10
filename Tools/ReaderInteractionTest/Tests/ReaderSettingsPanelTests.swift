import XCTest

final class ReaderSettingsPanelTests: XCTestCase {
    private let app = XCUIApplication()
    private let route = "--reader-settings-mode"
    private let prefix = "reader.settings."

    func testRoomyPanelLayoutAndLiveAppearancePersist() throws {
        launch("--reset-reader-settings")
        expectState(["mode=0", "theme=0", "font=20.0", "follow=false"])

        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix + "tile."))
        XCTAssertEqual(tiles.count, 8)
        let firstRow = ["display", "spacing", "speech", "highlight"].map { app.buttons[prefix + "tile." + $0] }
        let secondRow = ["bubbles", "title", "furniture", "more"].map { app.buttons[prefix + "tile." + $0] }
        assertLeftToRight(firstRow)
        assertLeftToRight(secondRow)
        XCTAssertLessThan(try XCTUnwrap(firstRow.map { $0.frame.midY }.max()),
                          try XCTUnwrap(secondRow.map { $0.frame.midY }.min()))

        assertLeftToRight([5, 1, 0, 6, 7, 11].map { app.buttons[prefix + "paper.\($0)"] })
        assertLeftToRight([3, 8, 9, 4, 10].map { app.buttons[prefix + "paper.\($0)"] })
        XCTAssertTrue(control("font.menu").isHittable)
        tap(control("font.down"))
        expectState(["font=19.0"])
        tap(control("font.up"))
        expectState(["font=20.0"])
        let slider = app.sliders[prefix + "font.slider"]
        XCTAssertTrue(slider.isHittable)
        slider.adjust(toNormalizedSliderPosition: 0.75)
        let dayFont = try XCTUnwrap(state.label.split(separator: " ").first { $0.hasPrefix("font=") })
        XCTAssertGreaterThan(try XCTUnwrap(Double(dayFont.dropFirst("font=".count))), 20)

        tap(control("paper.7"))
        expectState(["mode=0", "theme=7", String(dayFont)])
        tap(control("paper.4"))
        expectState(["mode=1", "theme=4"])

        // Following the (light) system restores the saved day layout; a night
        // paper can still be selected without forcing a change of active mode.
        tap(control("followSystem"))
        expectState(["follow=true", "mode=0", "theme=7", String(dayFont)])
        tap(control("paper.8"))
        expectState(["mode=0", "theme=7", String(dayFont)])
        tap(app.buttons["reader-settings-fixture.system"])
        expectState(["follow=true", "mode=1", "theme=8"])

        app.terminate()
        launch("--reader-settings-system-dark") // Same system appearance, no defaults reset.
        expectState(["follow=true", "mode=1", "theme=8"])
        tap(app.buttons["reader-settings-fixture.system"])
        expectState(["follow=true", "mode=0", "theme=7", String(dayFont)])
    }

    func testNarrowTurnPillsAndRealFurnitureSheet() {
        launch("--reset-reader-settings", "--reader-settings-narrow")
        expectState(["page=0", "header=false", "footer=true"])

        tap(control("turn.curl"))
        expectState(["page=1", "turn=1"])
        let verticalID = prefix + "turn.vertical"
        let vertical = app.buttons[verticalID]
        let pills = app.scrollViews.containing(.button, identifier: verticalID).firstMatch
        for _ in 0..<3 where !vertical.isHittable {
            XCTAssertTrue(pills.exists, "The turn controls must be horizontally scrollable")
            pills.swipeLeft()
        }
        tap(vertical)
        expectState(["page=0", "turn=1"])

        tap(control("tile.furniture"))
        let header = app.switches[prefix + "header"]
        let footer = app.switches[prefix + "footer"]
        XCTAssertTrue(header.waitForExistence(timeout: 4))
        XCTAssertEqual(header.value as? String, "0")
        XCTAssertEqual(footer.value as? String, "1")
        tap(header)
        tap(footer)
        tap(app.buttons["reader-settings-fixture.done"])
        expectState(["header=true", "footer=false"])
        XCTAssertTrue(control("tile.furniture").isHittable)
    }

    func testCompleteSettingsSectionsAndLiveDisplay() {
        launch("--reset-reader-settings")
        tap(control("tile.display"))
        let statusBar = app.switches["reader.display.statusBar"]
        XCTAssertTrue(statusBar.waitForExistence(timeout: 6))
        XCTAssertNotNil(statusBar.value as? String)
        tap(statusBar)
        let simplified = app.switches["reader.display.simplified"]
        tap(simplified)
        let themes = app.segmentedControls.buttons["主题"].firstMatch
        XCTAssertTrue(themes.waitForExistence(timeout: 4))
        themes.tap()
        XCTAssertTrue(app.switches["reader.settings.fullScreen"].waitForExistence(timeout: 4))
        app.segmentedControls.buttons["显示"].firstMatch.tap()
        XCTAssertEqual(statusBar.value as? String, "1")
        let rules = app.buttons["reader.display.regex"]
        for _ in 0..<3 where !rules.isHittable { app.swipeUp() }
        tap(rules)
        let enabled = app.switches["reader.regexHighlight.enabled"]
        let rulesDone = app.buttons["reader.regexHighlight.done"]
        XCTAssertTrue(rulesDone.waitForExistence(timeout: 8))
        let ready = NSPredicate { element, _ in
            (element as? XCUIElement)?.isHittable == true
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: enabled)], timeout: 8), .completed)
        XCTAssertEqual(enabled.value as? String, "0")
        tap(enabled)
        XCTAssertEqual(enabled.value as? String, "1")
        tap(rulesDone)
        let enabledSummary = NSPredicate { element, _ in
            (element as? XCUIElement)?.label.contains("5 条启用") == true
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabledSummary, object: rules)], timeout: 8), .completed)
        tap(control("done"))
        expectState(["status=true", "simplified=true"])
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        addTeardownBlock { [app, route] in
            app.terminate()
            app.launchArguments = [route, "--cleanup-reader-settings"]
            app.launch()
            XCTAssertTrue(app.staticTexts["reader-settings-fixture.cleaned"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    private var state: XCUIElement { app.staticTexts["reader-settings-fixture.state"] }

    private func launch(_ flags: String...) {
        app.launchArguments = [route, "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + flags
        app.launch()
        XCTAssertTrue(state.waitForExistence(timeout: 8))
        XCTAssertTrue(control("panel").exists)
    }

    private func control(_ suffix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: prefix + suffix).firstMatch
    }

    private func assertLeftToRight(_ elements: [XCUIElement], file: StaticString = #filePath, line: UInt = #line) {
        for element in elements {
            XCTAssertTrue(element.isHittable, "\(element.identifier) must be tappable", file: file, line: line)
        }
        let centers = elements.map { $0.frame.midX }
        for (left, right) in zip(centers, centers.dropFirst()) {
            XCTAssertLessThan(left, right, "Expected left-to-right order", file: file, line: line)
        }
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.isHittable, "\(element) must be tappable", file: file, line: line)
        if element.elementType == .switch {
            // SwiftUI exposes the entire labeled row. A center tap hits the
            // label, not the native switch at the trailing edge.
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        } else {
            element.tap()
        }
    }

    private func expectState(_ tokens: [String], file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate { object, _ in
            guard let element = object as? XCUIElement else { return false }
            let fields = Set(element.label.split(separator: " ").map(String.init))
            return tokens.allSatisfy(fields.contains)
        }
        let update = XCTNSPredicateExpectation(predicate: predicate, object: state)
        XCTAssertEqual(XCTWaiter.wait(for: [update], timeout: 3), .completed,
                       "Expected \(tokens), got \(state.label)", file: file, line: line)
    }
}
