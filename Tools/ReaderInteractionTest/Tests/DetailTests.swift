import XCTest

final class DetailTests: XCTestCase {
    private var app: XCUIApplication!
    private let intro = "山风吹过旧书屋，旅人翻开林间笔记。\n灯下记录远行见闻，也记录归途。\n下一段故事，从清晨开始。"
    private var report: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "detail.fixture.report").firstMatch
    }
    private var scroll: XCUIElement { app.scrollViews.firstMatch }
    private var cover: XCUIElement { app.descendants(matching: .any)["detail.cover"].firstMatch }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
    }

    override func tearDownWithError() throws { app?.terminate() }

    private func launch(_ options: [String] = []) {
        app.launchArguments = ["--detail-mode", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + options
        app.launch()
        XCTAssertTrue(app.buttons["detail.back"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["detail.title"].exists)
        XCTAssertTrue(report.exists)
    }

    private func status(_ value: String) {
        let pending = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", value), object: report)
        XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 4), .completed, value)
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<9 {
            if element.exists && element.isHittable { return }
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.exists && element.isHittable, element.debugDescription)
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func checkCenteredCover(fraction: Double) {
        XCTAssertTrue(cover.exists)
        XCTAssertEqual(cover.frame.midX, scroll.frame.midX, accuracy: 2)
        XCTAssertEqual(cover.frame.width, scroll.frame.width * fraction, accuracy: 3)
        XCTAssertEqual(cover.frame.height, cover.frame.width * 1.5, accuracy: 3)
        XCTAssertGreaterThan(cover.frame.minY, app.buttons["detail.back"].frame.maxY)
        XCTAssertGreaterThan(app.staticTexts["detail.title"].frame.minY, cover.frame.maxY)
    }

    func testNovelHeroAndRealWorks() {
        launch(["--detail-related"])
        checkCenteredCover(fraction: 174.0 / 390)
        XCTAssertEqual(app.staticTexts["detail.title"].label, "林间札记")
        XCTAssertEqual(app.staticTexts["detail.author"].label, "离线作者")
        XCTAssertTrue(app.buttons["detail.latest"].label.contains("第三章 清晨出发"))
        let read = app.buttons["detail.read"]
        XCTAssertTrue(read.label.contains("继续阅读"))
        reveal(read)
        let toc = app.buttons["detail.hero.toc"]
        XCTAssertTrue(toc.isHittable)
        XCTAssertLessThanOrEqual(toc.frame.maxX, read.frame.minX + 0.5)
        XCTAssertEqual(toc.frame.height, read.frame.height, accuracy: 2)
        capture("novel-detail-top")
        toc.tap()
        status("toc=1")
        read.tap()
        status("read=1")

        let synopsis = app.staticTexts["detail.intro"]
        reveal(synopsis)
        XCTAssertEqual(synopsis.label, intro)
        let related = app.buttons["detail.related.work"].firstMatch
        reveal(related)
        XCTAssertTrue(related.label.contains("林间短篇集"))
        related.tap()
        status("related=1")
        let suggested = app.buttons["detail.similar.work"].firstMatch
        reveal(suggested)
        XCTAssertTrue(app.scrollViews["detail.similar.rail"].exists)
        capture("novel-intro-and-works")
        suggested.tap()
        status("related=2")
    }

    func testMangaHeroExpansionChapterAndCache() {
        launch(["--detail-manga", "--detail-off-shelf"])
        checkCenteredCover(fraction: 0.51)
        XCTAssertEqual(app.buttons["detail.shelfAction"].label, "加入书架")
        capture("manga-detail-top")
        app.buttons["detail.download"].tap()
        status("download=1")
        let read = app.buttons["detail.read"]
        reveal(read)
        XCTAssertLessThan(read.frame.maxX, app.buttons["detail.shelfAction"].frame.minX)
        read.tap()
        status("read=1")

        let expand = app.buttons["detail.introExpand"]
        reveal(expand)
        XCTAssertEqual(expand.label, "更多")
        let oldHeight = app.staticTexts["detail.intro"].frame.height
        expand.tap()
        XCTAssertGreaterThan(app.staticTexts["detail.intro"].frame.height, oldHeight)
        let source = app.buttons["detail.changeSource"]
        reveal(source)
        XCTAssertTrue(source.label.contains("离线漫画源"))
        XCTAssertTrue(source.label.contains("3"))
        source.tap()
        status("source=1")
        let chapter = app.buttons["detail.preview.chapter.2"]
        reveal(chapter)
        XCTAssertTrue(chapter.label.contains("第三章 清晨出发"))
        chapter.tap()
        status("chapter=1")
        capture("manga-chapters")
        XCTAssertFalse(app.staticTexts["同 IP 衍生作品"].exists)
        XCTAssertFalse(app.buttons["detail.editIntro"].exists)
    }

    func testLocalEditingAndInfoArePreserved() {
        launch()
        let info = app.buttons["detail.bookInfo"]
        reveal(info)
        info.tap()
        XCTAssertTrue(app.buttons["detail.info.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["detail.wordCount"].exists)
        XCTAssertFalse(app.staticTexts["detail.update.value"].exists)
        app.buttons["detail.changeCategory"].tap()
        status("category=1")
        app.buttons["detail.more"].tap()
        status("more=1")
        app.buttons["detail.shelfAction"].tap()
        status("remove=1")
        app.buttons["detail.back"].tap()
        status("back=1")
        let editor = app.buttons["detail.editIntro"]
        reveal(editor)
        editor.tap()
        status("editor=1")
        XCTAssertEqual(app.alerts.count, 0, "Fixture does not perform real mutations")
    }

    func testMissingMetadataInDark320PointLayout() {
        launch(["--detail-missing", "--detail-dark", "--detail-width-320", "--detail-source-book"])
        XCTAssertEqual(scroll.frame.width, 320, accuracy: 2)
        checkCenteredCover(fraction: 174.0 / 390)
        XCTAssertTrue(app.staticTexts["detail.author"].label.contains("作者未知"))
        XCTAssertFalse(app.buttons["detail.latest"].exists)
        XCTAssertTrue(app.buttons["detail.read"].label.contains("开始阅读"))
        capture("novel-missing-dark-320")
        let description = app.staticTexts["detail.intro"]
        reveal(description)
        XCTAssertEqual(description.label, "暂无简介")
        XCTAssertFalse(app.buttons["detail.introExpand"].exists)
        XCTAssertFalse(app.buttons["detail.editIntro"].exists)
        let source = app.buttons["detail.changeSource"]
        reveal(source)
        XCTAssertFalse(source.label.contains("· 0"))
        XCTAssertTrue(app.staticTexts["暂无章节"].exists)
        XCTAssertFalse(app.staticTexts["更多同类作品"].exists)
    }
}
