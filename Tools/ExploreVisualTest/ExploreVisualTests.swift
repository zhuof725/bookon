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
