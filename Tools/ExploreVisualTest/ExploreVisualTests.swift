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
        let keys = Set((0...4).map { "asymmetric-\($0)" })
        let frames = try await capture(.asymmetric, name: "Asymmetric shelf", keys: keys)
        let main = try XCTUnwrap(frames["asymmetric-0"])
        check(main, x: 32, width: 156, height: 236)
        for column in 0..<2 {
            let top = try XCTUnwrap(frames["asymmetric-\(column * 2 + 1)"])
            let bottom = try XCTUnwrap(frames["asymmetric-\(column * 2 + 2)"])
            let x = CGFloat(200 + 86 * column)
            check(top, x: x, width: 74, height: 112)
            check(bottom, x: x, width: 74, height: 112)
            XCTAssertEqual(top.minY, main.minY, accuracy: 0.5)
            XCTAssertEqual(bottom.minY - top.maxY, 12, accuracy: 0.5)
            XCTAssertEqual(bottom.maxY, main.maxY, accuracy: 0.5)
        }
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
        let lastTopVisible = expectation(description: "Unpaired top cover reached the viewport")
        let paired = expectation(description: "New book filled the last bottom slot")
        var reachedTail = false
        var frames: [String: CGRect] = [:]
        var original: CGRect?
        var didPair = false
        let host = UIHostingController(rootView: ExploreScrollFixture(probe: probe, report: { update in
            frames = update
            guard let top = update["append-7"], top.maxX > 0, top.minX < ExploreFixture.width else { return }
            if original == nil, probe.showTail {
                original = top
                lastTopVisible.fulfill()
            }
            if update["append-8"] != nil, !didPair {
                didPair = true
                paired.fulfill()
            }
        }, onTail: {
            if !reachedTail { reachedTail = true; ready.fulfill() }
        }))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKey() }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(reachedTail, "A lazily created offscreen tail must not fetch the next page")
        probe.showTail = true
        await fulfillment(of: [ready, lastTopVisible], timeout: 5)
        XCTAssertNil(frames["append-8"], "An incomplete column may only be filled by a real book")
        probe.loadedNextPage = true
        await fulfillment(of: [paired], timeout: 5)
        let originalTop = try XCTUnwrap(original)
        let top = try XCTUnwrap(frames["append-7"])
        let bottom = try XCTUnwrap(frames["append-8"])
        XCTAssertEqual(top.minX, originalTop.minX, accuracy: 1, "Existing books should not move when the column fills")
        XCTAssertEqual(bottom.minX, top.minX, accuracy: 0.5)
        XCTAssertEqual(bottom.minY - top.maxY, 12, accuracy: 0.5)
    }

    @MainActor func testStackTopicFanAndBookRows() async throws {
        let keys: Set<String> = ["topic-0-wide", "topic-1-narrow", "topic-0-row"]
        let frames = try await capture(.topicStack, name: "Stack topic detail", keys: keys)
        let front = try XCTUnwrap(frames["topic-0-wide"])
        let rear = try XCTUnwrap(frames["topic-1-narrow"])
        let row = try XCTUnwrap(frames["topic-0-row"])
        XCTAssertEqual(front.midX, ExploreFixture.width / 2, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(front.minY, 10)
        XCTAssertGreaterThan(rear.minY, front.minY)
        XCTAssertEqual(rear.maxY, front.maxY, accuracy: 0.5)
        XCTAssertGreaterThan(row.minY, front.maxY)
        XCTAssertEqual(row.width, 58, accuracy: 0.5)
    }

    @MainActor func testBentoTopicKeepsFeaturedPairOverGrid() async throws {
        let keys: Set<String> = ["topic-0-wide", "topic-1-wide", "topic-2-wide", "topic-3-wide"]
        for scheme in [ColorScheme.light, .dark] {
            let frames = try await capture(.topicBento, scheme: scheme, name: "Bento topic detail – \(scheme)", keys: keys) { image, frames in
                let first = try XCTUnwrap(frames["topic-0-wide"])
                let page = try pixel(in: image, at: CGPoint(x: 6, y: 5), scale: 2)
                let featured = try pixel(in: image, at: CGPoint(x: 6, y: first.midY), scale: 2)
                XCTAssertLessThanOrEqual((featured.max() ?? 0) - (featured.min() ?? 0), 8,
                                         "The featured section must not introduce a saturated slab")
                for (actual, base) in zip(featured, page) {
                    XCTAssertEqual(Double(actual), Double(base), accuracy: 29)
                }
            }
            let first = try XCTUnwrap(frames["topic-0-wide"])
            let second = try XCTUnwrap(frames["topic-1-wide"])
            let third = try XCTUnwrap(frames["topic-2-wide"])
            let fourth = try XCTUnwrap(frames["topic-3-wide"])
            XCTAssertGreaterThan(first.minY, 8)
            XCTAssertEqual(first.minY, second.minY, accuracy: 0.5)
            XCTAssertEqual(first.width, second.width, accuracy: 0.5)
            XCTAssertEqual(first.minX, third.minX, accuracy: 0.5)
            XCTAssertEqual(second.minX, fourth.minX, accuracy: 0.5)
            XCTAssertGreaterThan(second.minX, first.maxX)
            XCTAssertGreaterThan(third.minY, first.maxY)
        }
    }

    @MainActor func testStackTopicNavbarCoversStatusAreaWhileScrolling() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        let probe = ExploreTopicNavProbe()
        let homeReady = expectation(description: "Explore scroll viewport is laid out")
        let loading = expectation(description: "Unloaded topic destination is visible")
        let opened = expectation(description: "First cover is laid out after loading")
        let scrolled = expectation(description: "End of topic has scrolled into view")
        var frames: [String: CGRect] = [:]
        var didLayoutHome = false
        var didOpen = false
        var didScroll = false
        var didLoadViewport = false
        let host = UIHostingController(rootView: ExploreTopicNavFixture(probe: probe, style: .stack) { update in
            frames = update
            if update["home-scroll"] != nil && !didLayoutHome {
                didLayoutHome = true
                homeReady.fulfill()
            }
            if update["topic-viewport"] != nil && !didLoadViewport {
                didLoadViewport = true
                loading.fulfill()
            }
            if update["topic-viewport"] != nil && update["topic-0-wide"] != nil && !didOpen {
                didOpen = true
                opened.fulfill()
            }
            if probe.showTail, let viewport = update["topic-viewport"], let tail = update["topic-tail"],
               tail.intersects(viewport), !didScroll {
                didScroll = true
                scrolled.fulfill()
            }
        })
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKey() }
        window.layoutIfNeeded()
        await fulfillment(of: [homeReady], timeout: 6)
        let safeTop = window.safeAreaInsets.top
        XCTAssertGreaterThan(safeTop, 24, "Fixture must keep the native status-bar safety region")
        let homeScroll = try XCTUnwrap(frames["home-scroll"])
        XCTAssertGreaterThanOrEqual(homeScroll.minY, safeTop - 1)
        probe.open = true
        await fulfillment(of: [loading], timeout: 6)
        try await Task.sleep(for: .milliseconds(450))
        let bar = try XCTUnwrap(visibleNavigationBar(in: window))
        let viewportTop = bar.convert(bar.bounds, to: window).maxY
        try assertBlueHeader(in: window, safeTop: safeTop, viewportTop: viewportTop, name: "Topic while loading")

        probe.booksLoaded = true
        await fulfillment(of: [opened], timeout: 6)
        try await Task.sleep(for: .milliseconds(200))
        let viewport = try XCTUnwrap(frames["topic-viewport"])
        let first = try XCTUnwrap(frames["topic-0-wide"])
        XCTAssertEqual(viewport.minY, viewportTop, accuracy: 2, "Scroll viewport must start directly below the native bar")
        XCTAssertEqual(first.minY - viewportTop, 11, accuracy: 2, "Only the hero's deliberate cover padding may precede the fan")
        try assertBlueHeader(in: window, safeTop: safeTop, viewportTop: viewportTop, name: "Topic with colored status bar")

        probe.showTail = true
        await fulfillment(of: [scrolled], timeout: 6)
        let scrolledViewport = try XCTUnwrap(frames["topic-viewport"])
        XCTAssertEqual(scrolledViewport.minY, viewport.minY, accuracy: 1)
        XCTAssertEqual(bar.convert(bar.bounds, to: window).maxY, viewportTop, accuracy: 1)
        try assertBlueHeader(in: window, safeTop: safeTop, name: "Topic after scrolling")
    }

    @MainActor private func visibleNavigationBar(in view: UIView) -> UINavigationBar? {
        guard !view.isHidden, view.alpha > 0.01 else { return nil }
        if let bar = view as? UINavigationBar, !bar.bounds.isEmpty { return bar }
        return view.subviews.reversed().lazy.compactMap { self.visibleNavigationBar(in: $0) }.first
    }

    @MainActor private func assertBlueHeader(in window: UIWindow, safeTop: CGFloat,
                                            viewportTop: CGFloat? = nil, name: String) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let artwork = try XCTUnwrap(image.cgImage)
        let sRGB = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        // Test away from the status glyphs, notch, toolbar buttons and their shadows.
        var points: [(point: CGPoint, tolerance: Double)] = [
            (CGPoint(x: 16, y: safeTop * 0.3), 13),
            (CGPoint(x: window.bounds.midX, y: safeTop + 10), 13)
        ]
        if let viewportTop {
            // The short loading hero already darkens through its gradient. Keep the
            // toolbar check tight, but sample the gradient with its own color range.
            points += [3, 12, 32].map { (CGPoint(x: 8, y: viewportTop + CGFloat($0)), 28) }
        }
        for (point, tolerance) in points {
            let cell = try XCTUnwrap(artwork.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
            var rgb = [UInt8](repeating: 0, count: 4)
            try rgb.withUnsafeMutableBytes { buffer in
                let sample = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 1, height: 1,
                    bitsPerComponent: 8, bytesPerRow: 4, space: sRGB,
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                sample.draw(cell, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            for (channel, expected) in zip(rgb.prefix(3), [0x35, 0x67, 0x80]) {
                XCTAssertEqual(Double(channel), Double(expected), accuracy: tolerance, "Unexpected header backing at \(point): \(rgb)")
            }
        }
    }

    private func check(_ frame: CGRect, x: CGFloat, width: CGFloat, height: CGFloat,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(frame.minX, x, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(frame.width, width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(frame.height, height, accuracy: 0.5, file: file, line: line)
    }

    @MainActor private func pixel(in image: UIImage, at point: CGPoint, scale: CGFloat) throws -> [UInt8] {
        let artwork = try XCTUnwrap(image.cgImage)
        let origin = CGPoint(x: floor(point.x * scale), y: floor(point.y * scale))
        let cell = try XCTUnwrap(artwork.cropping(to: CGRect(origin: origin, size: CGSize(width: 1, height: 1))))
        let sRGB = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var rgb = [UInt8](repeating: 0, count: 4)
        try rgb.withUnsafeMutableBytes { buffer in
            let sample = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4, space: sRGB,
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
            sample.draw(cell, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Array(rgb.prefix(3))
    }

    @MainActor private func capture(_ panel: ExploreFixtureCanvas.Panel, scheme: ColorScheme = .light,
                                    name: String, keys: Set<String>,
                                    inspect: (UIImage, [String: CGRect]) throws -> Void = { _, _ in }) async throws -> [String: CGRect] {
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
        try inspect(image, frames)
        return frames
    }
}
