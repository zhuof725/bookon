import SwiftUI
import UIKit
import XCTest
@testable import ExploreVisualHost

final class ExploreVisualTests: XCTestCase {
    @MainActor func testEditorialRail() async throws {
        let frames = try await capture(.editorial, name: "Editorial initial peek", keys: ["stack", "bento", "editorial-rail"])
        let rail = try XCTUnwrap(frames["editorial-rail"])
        let stack = try XCTUnwrap(frames["stack"])
        let bento = try XCTUnwrap(frames["bento"])
        XCTAssertEqual(rail.minX, 0, accuracy: 0.5)
        XCTAssertEqual(rail.width, 390, accuracy: 0.5)
        check(stack, x: 32, width: 240, height: 320)
        check(bento, x: 288, width: 240, height: 320)
        XCTAssertEqual(stack.minY, bento.minY, accuracy: 0.5)
        XCTAssertEqual(rail.intersection(bento).width, 102, accuracy: 0.5)
        let dark = try await capture(.bento, scheme: .dark, name: "Bento full, dark",
                                     keys: ["bento-full", "bento-4", "bento-2"])
        let card = try XCTUnwrap(dark["bento-full"])
        let hero = try XCTUnwrap(dark["bento-4"])
        let right = try XCTUnwrap(dark["bento-2"])
        check(hero, x: card.minX + 18, width: 108, height: 168)
        check(right, x: card.minX + 198, width: 52, height: 79)
        XCTAssertEqual(hero.minY - card.minY, 34, accuracy: 0.5)
        XCTAssertEqual(right.maxX - card.maxX, 10, accuracy: 0.5)
    }

    @MainActor func testShelfSizes() async throws {
        let frames = try await capture(.shelves, name: "Standard and compact shelves", keys: ["standard-0", "compact-0"])
        check(try XCTUnwrap(frames["standard-0"]), x: 32, width: 156, height: 236)
        check(try XCTUnwrap(frames["compact-0"]), x: 32, width: 70.5, height: 104)
    }

    @MainActor func testAsymmetricShelf() async throws {
        let frames = try await capture(.asymmetric, name: "Asymmetric shelf", keys: ["asymmetric-0", "asymmetric-1", "asymmetric-2"])
        let main = try XCTUnwrap(frames["asymmetric-0"])
        let top = try XCTUnwrap(frames["asymmetric-1"])
        let bottom = try XCTUnwrap(frames["asymmetric-2"])
        check(main, x: 32, width: 156, height: 236)
        check(top, x: 200, width: 74, height: 112)
        check(bottom, x: 200, width: 74, height: 112)
        XCTAssertEqual(top.minY, main.minY, accuracy: 0.5)
        XCTAssertEqual(bottom.minY - top.maxY, 12, accuracy: 0.5)
        XCTAssertEqual(bottom.maxY, main.maxY, accuracy: 0.5)
    }

    @MainActor func testChartColumns() async throws {
        let keys: Set<String> = ["chart-0", "chart-1", "chart-2", "chart-3"]
        let frames = try await capture(.chart, name: "Horizontal chart columns", keys: keys)
        let first = try XCTUnwrap(frames["chart-0"])
        let second = try XCTUnwrap(frames["chart-1"])
        let third = try XCTUnwrap(frames["chart-2"])
        let next = try XCTUnwrap(frames["chart-3"])
        check(first, x: 32, width: 52, height: 75)
        check(next, x: 336, width: 52, height: 75)
        XCTAssertEqual(first.minY, next.minY, accuracy: 0.5)
        XCTAssertEqual(second.minY - first.minY, 97.5, accuracy: 0.5)
        XCTAssertEqual(third.minY - second.minY, 97.5, accuracy: 0.5)
    }

    @MainActor func testAsymmetricTailLoadsWhenVisible() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let probe = ExploreScrollProbe()
        let ready = expectation(description: "Horizontal end entered the viewport")
        var reachedTail = false
        let host = UIHostingController(rootView: ExploreScrollFixture(probe: probe) {
            if !reachedTail { reachedTail = true; ready.fulfill() }
        })
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKey() }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(reachedTail, "A lazily created offscreen tail must not fetch the next page")
        probe.showTail = true
        await fulfillment(of: [ready], timeout: 5)
    }

    @MainActor func testStackTopicFanAndBookRows() async throws {
        let keys: Set<String> = ["topic-back", "topic-0-wide", "topic-1-narrow", "topic-0-row"]
        let frames = try await capture(.topicStack, name: "Stack topic detail", keys: keys)
        let back = try XCTUnwrap(frames["topic-back"])
        let front = try XCTUnwrap(frames["topic-0-wide"])
        let rear = try XCTUnwrap(frames["topic-1-narrow"])
        let row = try XCTUnwrap(frames["topic-0-row"])
        XCTAssertEqual(back.size, CGSize(width: 44, height: 44))
        XCTAssertEqual(front.midX, ExploreFixture.width / 2, accuracy: 0.5)
        XCTAssertGreaterThan(front.minY, back.maxY)
        XCTAssertGreaterThan(rear.minY, front.minY)
        XCTAssertEqual(rear.maxY, front.maxY, accuracy: 0.5)
        XCTAssertGreaterThan(row.minY, front.maxY)
        XCTAssertEqual(row.width, 58, accuracy: 0.5)
    }

    @MainActor func testBentoTopicKeepsFeaturedPairOverGrid() async throws {
        let keys: Set<String> = ["topic-back", "topic-0-wide", "topic-1-wide", "topic-2-wide", "topic-3-wide"]
        let frames = try await capture(.topicBento, name: "Bento topic detail", keys: keys)
        let back = try XCTUnwrap(frames["topic-back"])
        let first = try XCTUnwrap(frames["topic-0-wide"])
        let second = try XCTUnwrap(frames["topic-1-wide"])
        let third = try XCTUnwrap(frames["topic-2-wide"])
        let fourth = try XCTUnwrap(frames["topic-3-wide"])
        XCTAssertGreaterThan(first.minY, back.maxY)
        XCTAssertEqual(first.minY, second.minY, accuracy: 0.5)
        XCTAssertEqual(first.width, second.width, accuracy: 0.5)
        XCTAssertEqual(first.minX, third.minX, accuracy: 0.5)
        XCTAssertEqual(second.minX, fourth.minX, accuracy: 0.5)
        XCTAssertGreaterThan(second.minX, first.maxX)
        XCTAssertGreaterThan(third.minY, first.maxY)
    }

    private func check(_ frame: CGRect, x: CGFloat, width: CGFloat, height: CGFloat,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(frame.minX, x, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(frame.width, width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(frame.height, height, accuracy: 0.5, file: file, line: line)
    }

    @MainActor private func capture(_ panel: ExploreFixtureCanvas.Panel, scheme: ColorScheme = .light,
                                    name: String, keys: Set<String>) async throws -> [String: CGRect] {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        let ready = expectation(description: "Geometry for \(name)")
        var frames: [String: CGRect] = [:]
        var fulfilled = false
        let host = UIHostingController(rootView: ExploreFixtureCanvas(panel: panel, scheme: scheme) { update in
            frames = update
            if !fulfilled && keys.isSubset(of: update.keys) {
                fulfilled = true
                ready.fulfill()
            }
        })
        host.safeAreaRegions = []
        window.rootViewController = root
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        root.addChild(host)
        root.view.addSubview(host.view)
        host.view.frame = CGRect(x: 0, y: 80, width: ExploreFixture.width, height: panel.height)
        host.didMove(toParent: root)
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            previous?.makeKey()
        }
        window.layoutIfNeeded()
        await fulfillment(of: [ready], timeout: 5)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        var didDraw = false
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image { _ in
            didDraw = host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        XCTAssertTrue(didDraw, "Could not render \(name)")
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return frames
    }
}
