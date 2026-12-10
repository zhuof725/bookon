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
        tap(control("done"))
        expectState(["header=true", "footer=false"])
        XCTAssertTrue(control("tile.furniture").isHittable)
    }

    func testMoreOpensThemeAndCanSwitchToDisplayAndSpeech() {
        launch("--reset-reader-settings")
        tap(control("tile.more"))
        let curl = app.segmentedControls.buttons["仿真"].firstMatch
        let fullScreen = app.switches[prefix + "fullScreen"]
        let swipeUpToExit = app.switches[prefix + "swipeUpToExit"]
        XCTAssertTrue(curl.waitForExistence(timeout: 8))
        XCTAssertTrue(fullScreen.isHittable, "更多设置 must open on 主题")
        XCTAssertFalse(app.buttons["reader.regexHighlight.done"].exists)
        XCTAssertTrue(swipeUpToExit.exists)

        tap(curl)
        XCTAssertTrue(app.staticTexts[prefix + "turn.hint"].label.contains("卷曲"))
        XCTAssertEqual(fullScreen.value as? String, "0")
        tap(fullScreen)
        XCTAssertEqual(fullScreen.value as? String, "1")
        XCTAssertTrue(app.staticTexts[prefix + "fullScreen.hint"].label.contains("左右两侧"))
        capture("reader-more-theme")

        tap(app.segmentedControls.buttons["显示"].firstMatch)
        let statusBar = app.switches["reader.display.statusBar"]
        XCTAssertTrue(statusBar.waitForExistence(timeout: 6))
        tap(statusBar)
        tap(app.switches["reader.display.simplified"])
        tap(app.segmentedControls.buttons["朗读"].firstMatch)
        XCTAssertTrue(app.staticTexts["reader-settings-fixture.speech"].waitForExistence(timeout: 4))
        tap(app.buttons[prefix + "done"])
        expectState(["page=1", "turn=1", "status=true", "simplified=true"])

        tap(control("tile.display"))
        XCTAssertTrue(statusBar.waitForExistence(timeout: 6))
        XCTAssertEqual(statusBar.value as? String, "1")
        XCTAssertFalse(fullScreen.isHittable)
    }

    func testHighlightDirectlyOpensRegexAndPersistsSwitches() {
        launch("--reset-reader-settings")
        let enabled = app.switches["reader.regexHighlight.enabled"]
        let done = app.buttons["reader.regexHighlight.done"]
        let builtin = app.switches["reader.regexHighlight.rule.builtin.doubleCurly.toggle"]
        tap(control("tile.highlight"))
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        XCTAssertTrue(app.navigationBars["正则高亮"].exists)
        XCTAssertFalse(app.segmentedControls[prefix + "tabs"].exists)
        XCTAssertEqual(enabled.value as? String, "0")
        tap(enabled)
        XCTAssertEqual(enabled.value as? String, "1")
        XCTAssertEqual(builtin.value as? String, "1")
        tap(builtin)
        XCTAssertEqual(builtin.value as? String, "0")
        tap(done)

        tap(control("tile.highlight"))
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        XCTAssertEqual(enabled.value as? String, "1")
        XCTAssertEqual(builtin.value as? String, "0")
        let addRule = app.buttons["reader.regexHighlight.add"]
        for _ in 0..<5 where !addRule.isHittable { app.swipeUp() }
        XCTAssertTrue(app.descendants(matching: .any)["reader.regexHighlight.empty"].exists)
        capture("reader-highlight-rules")
        tap(addRule)
        XCTAssertTrue(app.buttons["reader.regexHighlight.editor.save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["reader.regexHighlight.editor.name"].exists)
    }

    func testMyReadingSettingsUsesSamePageAndKeepsTabBar() {
        app.launchArguments = [route, "--profile-reader-settings", "--reset-reader-settings",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let bar = app.tabBars.firstMatch
        let profile = bar.buttons["我的"]
        XCTAssertTrue(profile.waitForExistence(timeout: 12))
        tap(profile)

        let entry = app.buttons["library.readerSettings"]
        let back = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
                                                   prefix + "back", "返回我的")).firstMatch
        let done = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
                                                   prefix + "done", "完成")).firstMatch
        let curl = app.segmentedControls.buttons["仿真"].firstMatch
        let display = app.segmentedControls.buttons["显示"].firstMatch
        let speech = app.segmentedControls.buttons["朗读"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 6))
        tap(entry)
        XCTAssertTrue(curl.waitForExistence(timeout: 6))
        if !back.isHittable || !done.isHittable {
            capture("profile-reader-settings-navigation-failure")
        }
        XCTAssertTrue(back.isHittable, app.debugDescription)
        XCTAssertTrue(done.isHittable, app.debugDescription)
        XCTAssertTrue(profile.isSelected)
        XCTAssertTrue(bar.buttons["书架"].isHittable)
        tap(curl)
        capture("profile-reader-settings")

        tap(display)
        let statusBar = app.switches["reader.display.statusBar"]
        XCTAssertTrue(statusBar.waitForExistence(timeout: 6))
        XCTAssertEqual(statusBar.value as? String, "0")
        tap(statusBar)
        tap(speech)
        XCTAssertTrue(app.staticTexts["reader-settings-fixture.speech"].waitForExistence(timeout: 5))
        tap(back)
        XCTAssertTrue(entry.waitForExistence(timeout: 6))

        tap(entry)
        XCTAssertTrue(curl.waitForExistence(timeout: 6), "Reopening should start on 主题")
        tap(done)
        XCTAssertTrue(entry.waitForExistence(timeout: 6))
        tap(bar.buttons["书架"])
        XCTAssertTrue(state.waitForExistence(timeout: 6))
        expectState(["page=1", "turn=1", "status=true"])
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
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
