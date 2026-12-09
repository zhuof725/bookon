import XCTest

final class CoverTurnTests: XCTestCase {
    func testCoverGeometryCancellationAndChapterAdoption() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--cover-mode"]
        app.launch()
        XCTAssertTrue(app.staticTexts["cover-state"].waitForExistence(timeout: 10))
        expect(app, chapter: 0, page: 0, commits: 0)
        try drag(app, from: 0.86, to: 0.16)
        expect(app, chapter: 0, page: 1, commits: 0)
        try assertCover(app)

        // 章末短拖撤回：仍留在旧章末，不改进度。
        try drag(app, from: 0.86, to: 0.77)
        expect(app, chapter: 0, page: 1, commits: 0)
        try assertCover(app)
        try drag(app, from: 0.86, to: 0.15)
        expect(app, chapter: 1, page: 0, commits: 1)
        try assertCover(app)

        app.buttons["cover-theme"].tap()
        app.buttons["cover-refresh"].tap()
        expect(app, chapter: 1, page: 0, commits: 1, revision: 1)
        try drag(app, from: 0.12, to: 0.21)
        expect(app, chapter: 1, page: 0, commits: 1, revision: 1)
        try assertCover(app)
        try drag(app, from: 0.12, to: 0.88)
        expect(app, chapter: 0, page: 1, commits: 2, revision: 1)
        try assertCover(app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.55)).tap()
        expect(app, chapter: 1, page: 0, commits: 3, revision: 1)
        XCTAssertEqual(app.statusBars.count, 0)
        // iOS 26 模拟器上 app.screenshot() 偶发等不到静止（翻页动画刚落定就请求快照），
        // 先让动画收尾，再取屏幕级截图：附件只是凭据，不该把整条用例判死。
        Thread.sleep(forTimeInterval: 1)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "cover-night-settled"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testTranslationMovesBothPagesTogetherInBothDirections() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--cover-mode", "--cover-translation"]
        app.launch()
        expect(app, chapter: 0, page: 0, commits: 0)
        for direction in [1.0, -1.0] {
            let forward = direction > 0
            try drag(app, from: forward ? 0.86 : 0.14, to: forward ? 0.16 : 0.84)
            expect(app, chapter: 0, page: forward ? 1 : 0, commits: 0)
            let (_, during, raw) = try metrics(app)
            let fromX = try XCTUnwrap(during[forward ? "coverX" : "underX"] as? Double)
            let toX = try XCTUnwrap(during[forward ? "underX" : "coverX"] as? Double)
            let width = try XCTUnwrap(during["width"] as? Double)
            XCTAssertLessThan(fromX * direction, -1, raw)
            XCTAssertGreaterThan(toX * direction, 1, raw)
            XCTAssertEqual(toX - fromX, direction * width, accuracy: 0.1, raw)
            XCTAssertEqual(during["corner"] as? Double, 0, raw)
            XCTAssertEqual(during["dim"] as? Double, 0, raw)
        }
    }

    func testInstantSwipesTapsAndChapterCompletion() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--cover-mode", "--cover-instant"]
        app.launch()
        expect(app, chapter: 0, page: 0, commits: 0)
        try drag(app, from: 0.86, to: 0.77)
        expect(app, chapter: 0, page: 0, commits: 0)
        try drag(app, from: 0.86, to: 0.16)
        expect(app, chapter: 0, page: 1, commits: 0)
        let (current, during, raw) = try metrics(app)
        XCTAssertEqual(current["idle"] as? Bool, true, raw)
        XCTAssertTrue(during.isEmpty, raw)  // 手势期间不产生任何视觉跟手进度。

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.55)).tap()
        expect(app, chapter: 0, page: 0, commits: 0)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.55)).tap()
        expect(app, chapter: 0, page: 1, commits: 0)
        try drag(app, from: 0.86, to: 0.16)
        expect(app, chapter: 1, page: 0, commits: 1)
        app.buttons["cover-external"].tap()
        expect(app, chapter: 2, page: 0, commits: 1)
        let completions = app.staticTexts["cover-completions"]
        let completed = NSPredicate(format: "label == %@", "2") // 快照接纳、外部换章各完成一次。
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: completed, object: completions)],
                                      timeout: 6), .completed)
    }

    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) throws {
        app.buttons["cover-arm"].tap()
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.55))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.55))
        start.press(forDuration: 0.03, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }
    private func expect(_ app: XCUIApplication, chapter: Int, page: Int, commits: Int, revision: Int = 0,
                        file: StaticString = #filePath, line: UInt = #line) {
        let state = app.staticTexts["cover-state"]
        let expected = "chapter=\(chapter);page=\(page);commits=\(commits);edges=0;revision=\(revision);bars=0"
        let titles = app.staticTexts.matching(identifier: "reader-footer-title")
        let condition = NSPredicate { _, _ in
            state.exists && state.label == expected && titles.count == 1
                && titles.element(boundBy: 0).label == "第\(chapter + 1)章，第\(page + 1)页，版本\(revision)"
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: condition, object: state)], timeout: 6), .completed,
                       state.exists ? state.label : "missing", file: file, line: line)
    }
    private func metrics(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line)
        throws -> ([String: Any], [String: Any], String) {
        app.buttons["cover-inspect"].tap()
        // 同 NativeReaderTests：点完立刻读会拿到初始空串，等报告写出字段再解析。
        let metrics = app.staticTexts["cover-metrics"]
        let ready = NSPredicate { _, _ in
            metrics.exists && metrics.label.contains("\"current\"") && metrics.label.contains("\"during\"")
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: metrics)],
                                      timeout: 10), .completed,
                       metrics.exists ? metrics.label : "missing", file: file, line: line)
        let raw = metrics.label
        let report = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        let current = try XCTUnwrap(report["current"] as? [String: Any])
        let during = try XCTUnwrap(report["during"] as? [String: Any])
        return (current, during, raw)
    }
    private func assertCover(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws {
        let (current, during, raw) = try metrics(app, file: file, line: line)
        XCTAssertEqual(current["idle"] as? Bool, true, raw, file: file, line: line)
        XCTAssertEqual(during["tracking"] as? Bool, true, raw, file: file, line: line)
        XCTAssertEqual(try XCTUnwrap(during["underX"] as? Double), 0, accuracy: 0.1, file: file, line: line)
        XCTAssertLessThan(try XCTUnwrap(during["coverX"] as? Double), -1, file: file, line: line)
        XCTAssertGreaterThan(try XCTUnwrap(during["corner"] as? Double), 1, file: file, line: line)
        XCTAssertGreaterThan(try XCTUnwrap(during["progress"] as? Double), 0.02, file: file, line: line)
        XCTAssertLessThanOrEqual(try XCTUnwrap(during["dim"] as? Double), 0.101, file: file, line: line)
    }
}
