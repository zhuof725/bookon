import UIKit
import XCTest

final class DetailTests: XCTestCase {
    private var app: XCUIApplication!
    private var events: [String] = []
    private var scheme = "light"
    private var report: XCUIElement { element("detail.fixture.report") }
    // Never use app.scrollViews.firstMatch: recommendations have their own rail.
    private var page: XCUIElement { app.scrollViews["detail.scroll"] }
    private var rail: XCUIElement { app.scrollViews["detail.similar.rail"] }
    private var chrome: [XCUIElement] {
        ["detail.back", "detail.shelfAction", "detail.more"].map { app.buttons[$0] }
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
    }

    override func tearDownWithError() throws { app?.terminate() }

    func testNativeChromeAndFooterKeepTheirOwnBackgrounds() throws {
        launch(["--detail-native-chrome", "--detail-cover", "--detail-works"])
        let viewport = page.frame
        let back = chrome[0].frame
        let statusPoint = CGPoint(x: 18, y: back.minY * 0.35)
        let toolbarPoint = CGPoint(x: app.frame.midX, y: back.midY)
        let edgePoint = CGPoint(x: viewport.minX + 9, y: viewport.minY + 5)
        let first = app.screenshot()
        let hero = try pixel(in: first, at: toolbarPoint)
        XCTAssertLessThan(hero.max() ?? 255, 130, "Top of the cover has a deep tint")
        assertRGB(try pixel(in: first, at: statusPoint), hero, within: 15)
        assertRGB(try pixel(in: first, at: edgePoint), hero, within: 15)

        reveal(rail, needsHit: false)
        // Keep pushing to the real end, not just to a partly visible rail.
        for _ in 0..<3 { scrollPage(towardsEnd: true) }
        let last = app.screenshot()
        let pageColor = [249, 249, 249]
        assertRGB(try pixel(in: last, at: toolbarPoint), pageColor, within: 10)
        assertRGB(try pixel(in: last, at: statusPoint), pageColor, within: 10)
        assertRGB(try pixel(in: last, at: CGPoint(x: viewport.minX + 9, y: page.frame.maxY - 6)), pageColor, within: 10)
        assertRGB(try pixel(in: last, at: CGPoint(x: 63, y: app.frame.maxY - 12)), pageColor, within: 10)
        XCTAssertEqual(chrome[0].frame, back, "The controls stay pinned when removing the tint")
        tap(app.buttons["detail.more"], expecting: "more")

        for _ in 0..<7 { scrollPage(towardsEnd: false) }
        assertRGB(try pixel(in: app.screenshot(), at: statusPoint), hero, within: 15)
        add(XCTAttachment(screenshot: first))
        add(XCTAttachment(screenshot: last))
    }

    func testNativeDetailUsesPreviewTintWithoutFullSizeCover() throws {
        launch(["--detail-native-chrome", "--detail-preview-tint"])
        let back = chrome[0].frame
        let painted = app.screenshot()
        let bar = try pixel(in: painted, at: CGPoint(x: app.frame.midX, y: back.midY))
        XCTAssertGreaterThan(bar[1] - bar[0], 20, "The preview tint is visible even before the detail image loads")
        let status = try pixel(in: painted, at: CGPoint(x: 18, y: back.minY * 0.35))
        let edge = try pixel(in: painted, at: CGPoint(x: page.frame.minX + 9, y: page.frame.minY + 5))
        assertRGB(status, bar, within: 15)
        assertRGB(edge, bar, within: 15)
        let attachment = XCTAttachment(screenshot: painted)
        attachment.name = "Detail – preview tint with no full-size cover"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCenteredPortraitAndFixedChrome() {
        launch(["--detail-cover"])
        assertHero()
        XCTAssertTrue(app.buttons["detail.read"].label.contains("继续阅读"))
        let latest = element("detail.latest")
        XCTAssertTrue(latest.exists)
        XCTAssertTrue(latest.label.contains("第三章 清晨出发"), latest.label)
        assertNoMadeUpMetadata(in: latest.label)
        XCTAssertFalse(app.buttons["detail.changeType"].exists, "No type menu without a callback")
        capture("detail-light-hero")
        let shelf = app.buttons["detail.shelfAction"]
        XCTAssertTrue(shelf.label.contains("移除书架"), shelf.label)
        tap(shelf, expecting: "remove")
        XCTAssertTrue(shelf.label.contains("移除书架"), "The fixture does not mutate the shelf")

        let fixedFrames = chrome.map(\.frame)
        let intro = app.staticTexts["detail.intro"]
        reveal(intro)
        XCTAssertTrue(intro.label.contains("下一段故事，从清晨开始。"))
        XCTAssertFalse(app.buttons["detail.introExpand"].exists, "The short intro needs no disclosure")
        XCTAssertEqual(chrome.map(\.frame), fixedFrames)
        XCTAssertTrue(chrome.allSatisfy(\.isHittable))
        XCTAssertFalse(isOnPage(element("detail.cover")), "Only the content scrolls")
    }

    func testIntroDisclosureAndNewestChapterPreview() {
        launch(["--detail-long-intro"])
        let intro = app.staticTexts["detail.intro"]
        let disclosure = app.buttons["detail.introExpand"]
        reveal(disclosure)
        XCTAssertTrue(intro.exists)
        let collapsedHeight = intro.frame.height
        XCTAssertEqual(disclosure.label, "更多")
        disclosure.tap()
        wait(for: NSPredicate(format: "label == %@", "收起"), on: disclosure)
        wait(for: NSPredicate { _, _ in intro.exists && intro.frame.height > collapsedHeight + 10 }, on: intro)
        XCTAssertTrue(intro.label.contains("到了海边，他把最后一页交给了守塔人。"))
        reveal(disclosure)
        disclosure.tap()
        wait(for: NSPredicate(format: "label == %@", "更多"), on: disclosure)
        wait(for: NSPredicate { _, _ in abs(intro.frame.height - collapsedHeight) <= 2 }, on: intro)
        expectEvents()
        tap(app.buttons["detail.editIntro"], expecting: "editor")

        let chapterData = [
            (3, "第三章 清晨出发", "chapter:3:fixture-detail/chapter-3"),
            (1, "第二章 灯下听雨", "chapter:1:fixture-detail/chapter-2"),
            (0, "第一章 山间书屋", "chapter:0:fixture-detail/chapter-1")
        ]
        let rows = chapterData.map { app.buttons["detail.preview.chapter.\($0.0)"] }
        reveal(rows[2])
        XCTAssertFalse(element("detail.preview.chapter.2").exists, "A volume is not a readable chapter")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "detail.preview.chapter.")).count, 3)
        assertAbove(rows[0], rows[1])
        assertAbove(rows[1], rows[2])
        for (row, data) in zip(rows, chapterData) {
            XCTAssertTrue(row.label.contains(data.1), row.label)
            assertNoMadeUpMetadata(in: row.label)
            tap(row, expecting: data.2)
        }
        let footer = app.buttons["detail.toc"]
        reveal(footer)
        XCTAssertTrue(footer.label.contains("查看全部目录"), footer.label)
        assertAbove(rows[2], footer)
        tap(footer, expecting: "toc")
        capture("detail-chapter-preview")
    }

    func testSourceActionsMetadataSheetAndRelatedWorks() {
        launch(["--detail-source-book", "--detail-off-shelf", "--detail-works"])
        XCTAssertTrue(app.buttons["detail.shelfAction"].label.contains("加入书架"))
        tap(app.buttons["detail.back"], expecting: "back")
        tap(app.buttons["detail.shelfAction"], expecting: "add")
        tap(app.buttons["detail.more"], expecting: "more")

        let info = app.buttons["detail.bookInfo"]
        let changeCategory = app.buttons["detail.changeCategory"]
        let done = app.buttons["detail.info.done"]
        XCTAssertFalse(changeCategory.exists, "Category control belongs to the sheet")
        reveal(info)
        info.tap()
        waitToTap(done)
        waitToDisappear(done)
        expectEvents()
        reveal(info)
        info.tap()
        waitToTap(changeCategory)
        waitToDisappear(done)
        expectEvents("category")

        let type = element("detail.changeType")
        reveal(type)
        XCTAssertTrue(type.label.contains("文本"), type.label)
        type.tap()
        let audio = app.buttons["音频"]
        waitToTap(audio)
        expectEvents("type:audio")
        tap(app.buttons["detail.read"], expecting: "read")
        tap(app.buttons["detail.hero.toc"], expecting: "toc")

        reveal(app.staticTexts["detail.intro"])
        XCTAssertFalse(element("detail.editIntro").exists, "Source intros stay read-only")
        let source = app.buttons["detail.changeSource"]
        reveal(source)
        XCTAssertTrue(source.label.contains("换源"), source.label)
        tap(source, expecting: "source")
        let author = work("detail.author.work", titled: "灯塔来信")
        tap(author, expecting: "work:fixture-author-lighthouse")

        reveal(rail, needsHit: false)
        let first = work("detail.similar.work", titled: "雾谷手记")
        tap(first, expecting: "work:fixture-similar-fog")
        let last = work("detail.similar.work", titled: "潮汐书屋")
        for _ in 0..<6 {
            if isOnPage(last) && last.isHittable { break }
            rail.swipeLeft(velocity: .slow)
        }
        XCTAssertTrue(isOnPage(last) && last.isHittable, "The last work must be reachable in the horizontal rail")
        last.tap()
        expectEvents("work:fixture-similar-tide")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        capture("detail-related-works")
    }

    func testMissingMetadataAt320PointsInDarkAppearance() {
        launch(["--detail-missing", "--detail-dark", "--detail-width-320"])
        XCTAssertEqual(page.frame.width, 320, accuracy: 1)
        assertHero(author: "作者未知")
        XCTAssertTrue(app.buttons["detail.read"].label.contains("开始阅读"))
        XCTAssertFalse(element("detail.latest").exists)
        capture("detail-320-dark-hero")

        let info = app.buttons["detail.bookInfo"]
        reveal(info)
        info.tap()
        let done = app.buttons["detail.info.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(element("detail.wordCount").exists)
        assertNoMadeUpMetadata(in: visibleLabels())
        waitToTap(done)
        waitToDisappear(done)

        let intro = app.staticTexts["detail.intro"]
        reveal(intro)
        XCTAssertTrue(intro.label.contains("暂无简介"), intro.label)
        XCTAssertFalse(element("detail.introExpand").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "detail.preview.chapter.")).count, 0)
        XCTAssertFalse(element("detail.author.work").exists)
        XCTAssertFalse(rail.exists)
        XCTAssertFalse(element("detail.similar.work").exists)
        assertNoMadeUpMetadata(in: visibleLabels())
        capture("detail-320-dark-empty")
        expectEvents()
    }

    private func launch(_ options: [String]) {
        events = []
        scheme = options.contains("--detail-dark") ? "dark" : "light"
        app.launchArguments = ["--detail-mode", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + options
        app.launch()
        if options.contains("--detail-native-chrome") {
            let open = app.buttons["detail.fixture.open"]
            XCTAssertTrue(open.waitForExistence(timeout: 8))
            open.tap()
        }
        XCTAssertTrue(app.buttons["detail.back"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["detail.title"].exists)
        XCTAssertTrue(page.exists, "The detail page, not the horizontal rail, owns vertical scrolling")
        expectEvents()
    }

    private func assertHero(author expectedAuthor: String = "离线作者") {
        let cover = element("detail.cover")
        let title = app.staticTexts["detail.title"]
        let author = element("detail.author")
        let toc = app.buttons["detail.hero.toc"]
        let read = app.buttons["detail.read"]
        let info = app.buttons["detail.bookInfo"]
        let viewport = page.frame
        XCTAssertEqual(title.label, "林间札记")
        XCTAssertTrue(author.label.contains(expectedAuthor), author.label)
        for item in chrome + [cover, title, author, info, toc, read] {
            XCTAssertTrue(item.exists, item.identifier)
            let frame = item.frame
            XCTAssertGreaterThan(frame.width, 0, item.identifier)
            XCTAssertGreaterThan(frame.height, 0, item.identifier)
            XCTAssertGreaterThanOrEqual(frame.minX, viewport.minX - 1, item.identifier)
            XCTAssertLessThanOrEqual(frame.maxX, viewport.maxX + 1, item.identifier)
        }
        XCTAssertEqual(cover.frame.width / viewport.width, 0.51, accuracy: 0.045)
        XCTAssertEqual(cover.frame.height / cover.frame.width, 1.4, accuracy: 0.06)
        for item in [cover, title, author] {
            XCTAssertEqual(item.frame.midX, viewport.midX, accuracy: 3, item.identifier)
        }
        for button in chrome {
            XCTAssertTrue(button.isHittable, button.identifier)
            assertAbove(button, cover)
        }
        for (left, right) in zip(chrome, chrome.dropFirst()) {
            XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX + 1)
            XCTAssertEqual(left.frame.midY, right.frame.midY, accuracy: 2)
        }
        assertAbove(cover, title)
        assertAbove(title, author)
        assertAbove(author, info)
        assertAbove(info, toc)
        assertAbove(info, read)
        XCTAssertLessThanOrEqual(toc.frame.maxX, read.frame.minX + 1)
    }

    private func assertAbove(_ upper: XCUIElement, _ lower: XCUIElement) {
        XCTAssertTrue(upper.exists)
        XCTAssertTrue(lower.exists)
        XCTAssertLessThanOrEqual(upper.frame.maxY, lower.frame.minY + 1,
                                 "\(upper.identifier) should precede \(lower.identifier)")
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func work(_ id: String, titled title: String) -> XCUIElement {
        app.buttons.matching(identifier: id)
            .matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    private func isOnPage(_ item: XCUIElement) -> Bool {
        guard item.exists else { return false }
        let frame = item.frame
        return page.frame.insetBy(dx: 0, dy: 3).contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    private func scrollPage(towardsEnd: Bool) {
        // Start at the leading edge, outside chapter buttons and rail cards.
        // A short controlled drag leaves overlap between successive viewports.
        let upper = page.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.23))
        let lower = page.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.76))
        (towardsEnd ? lower : upper).press(forDuration: 0.05, thenDragTo: towardsEnd ? upper : lower,
                                          withVelocity: .slow, thenHoldForDuration: 0.12)
    }

    private func reveal(_ item: XCUIElement, needsHit: Bool = true,
                        file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<8 {
            if isOnPage(item) && (!needsHit || item.isHittable) { return }
            // After expanding/collapsing content the target can move above the
            // viewport. Recover in either direction rather than only swipe up.
            let above = item.exists && item.frame.midY < page.frame.minY + 3
            scrollPage(towardsEnd: !above)
        }
        XCTAssertTrue(isOnPage(item) && (!needsHit || item.isHittable), item.debugDescription,
                      file: file, line: line)
    }

    private func tap(_ item: XCUIElement, expecting event: String) {
        if !chrome.contains(where: { $0.identifier == item.identifier }) { reveal(item) }
        XCTAssertTrue(item.isHittable, item.debugDescription)
        item.tap()
        expectEvents(event)
    }

    private func waitToTap(_ item: XCUIElement) {
        wait(for: NSPredicate { _, _ in item.exists && item.isHittable }, on: item)
        item.tap()
    }

    private func waitToDisappear(_ item: XCUIElement) {
        wait(for: NSPredicate(format: "exists == false"), on: item)
    }

    private func expectEvents(_ event: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        if let event { events.append(event) }
        let expected = scheme + "|" + events.joined(separator: ";")
        // Exact ordered events detect duplicate callbacks and cross-wired hit areas.
        wait(for: NSPredicate(format: "value == %@", expected), on: report, file: file, line: line)
    }

    private func wait(for predicate: NSPredicate, on item: XCUIElement,
                      file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed,
                       "\(predicate) for \(item.debugDescription)", file: file, line: line)
    }

    private func visibleLabels() -> String {
        (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex)
            .map(\.label).joined(separator: "\n")
    }

    private func assertNoMadeUpMetadata(in text: String, file: StaticString = #filePath, line: UInt = #line) {
        let invented = #"更新于|1970|2026/10/12|229\.7|11009|836|共\s*0\s*章|(?<!\d)0\s*字"#
        XCTAssertNil(text.range(of: invented, options: .regularExpression), text, file: file, line: line)
    }

    private func pixel(in screenshot: XCUIScreenshot, at point: CGPoint) throws -> [Int] {
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let x = floor(point.x * CGFloat(image.width) / app.frame.width)
        let y = floor(point.y * CGFloat(image.height) / app.frame.height)
        let cell = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cell, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return bytes.prefix(3).map(Int.init)
    }

    private func assertRGB(_ actual: [Int], _ expected: [Int], within tolerance: Int,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(zip(actual, expected).allSatisfy { abs($0.0 - $0.1) <= tolerance },
                      "RGB \(actual) should be within \(tolerance) of \(expected)", file: file, line: line)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
