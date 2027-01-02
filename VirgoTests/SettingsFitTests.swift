//
//  SettingsFitTests.swift
//  VirgoTests
//
//  Text only scales on iPad, so this belongs to the suite that CI runs there.
//

#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import Virgo

extension ToyboxTypeAccessibilityTests {
    @MainActor
    @Test(
        "Settings is never wider than the window, neither its list nor a section",
        arguments: [320, 390, 800, 1180] as [CGFloat], [DynamicTypeSize.large, .xxxLarge, .accessibility5]
    )
    func settingsFit(width: CGFloat, textSize: DynamicTypeSize) throws {
        let (userDefaults, suite) = TestUserDefaults.makeIsolated()
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let input = InputSettingsManager(userDefaults: userDefaults)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let size = CGSize(width: width, height: width < 800 ? 744 : 700)

        for section in SettingsSection.allCases {
            for showsDetail in width < 800 ? [false, true] : [true] {
                let name = "\(section.rawValue)\(showsDetail ? "" : " list") at \(Int(width))pt, \(textSize)"
                let screen = SettingsView(
                    section: section, showsDetail: showsDetail, userDefaults: userDefaults,
                    makeInput: {
                        InputSettingsView(layout: $0, onBack: $1, settingsManager: input, monitorsHardware: false)
                    }
                )
                .defaultAppStorage(userDefaults)
                .appThemeRoot()
                .environment(\.dynamicTypeSize, textSize)

                let window = Self.show(screen, size, in: scene)
                defer { window.isHidden = true }

                // Only a section scrolls. Content that is too wide widens the scroll view itself.
                let scrollViews = Self.allScrollViews(in: window)
                #expect(scrollViews.count == (showsDetail ? 1 : 0), "\(name)")
                for scrollView in scrollViews {
                    let frame = scrollView.convert(scrollView.bounds, to: window)
                    #expect(frame.minX >= -0.5 && frame.maxX <= width + 0.5, "\(name): \(frame)")
                    #expect(scrollView.contentSize.width <= scrollView.bounds.width + 0.5, "\(name)")
                    #expect(frame.height > 100 && scrollView.contentSize.height > 50, "\(name): \(frame)")
                }
                try Self.save(window, "settings-fit-ipad-\(name)")
            }
        }
    }

    /// The bar is either above the scroll view, in the title row, or in it with nothing to scroll.
    @MainActor
    @Test(
        "The bar of a moving drum never needs scrolling, also with larger text",
        arguments: [(320, 744), (390, 744), (1133, 612), (1180, 700)].map { CGSize(width: $0.0, height: $0.1) },
        [DynamicTypeSize.large, .xLarge, .xxxLarge, .accessibility5]
    )
    func movingDrumBarIsInSight(size: CGSize, textSize: DynamicTypeSize) throws {
        let (userDefaults, suite) = TestUserDefaults.makeIsolated()
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let screen = SettingsView(
            section: .drumNotation, showsDetail: true, userDefaults: userDefaults,
            move: DrumStaffMove(drum: .hiHatPedal, start: .line3, position: .belowLine2)
        )
        .defaultAppStorage(userDefaults)
        .appThemeRoot()
        .environment(\.dynamicTypeSize, textSize)
        .environment(\.colorScheme, .light)
        let window = Self.show(screen, size, in: scene)
        defer { window.isHidden = true }
        try Self.save(window, "settings-moving-ipad-\(Int(size.width)), \(textSize)")

        let scrollView = try #require(Self.allScrollViews(in: window).first)
        let visible = scrollView.convert(scrollView.bounds, to: window)
        // Only the bar has this colour.
        let painted = try Self.bounds(of: ToyboxTheme.light.neutralChip, in: window)
        let bar = try #require(painted, "the bar is out of sight")
        #expect(bar.height > 40, "the bar is cut off: \(bar)")
        if bar.maxY > visible.minY {
            #expect(scrollView.contentSize.height <= scrollView.bounds.height + 0.5, "\(bar) in \(visible)")
        }
    }

    /// The bar takes this layout when the others are too wide.
    @MainActor
    @Test("The bar's two lines have room for every name at 320pt", arguments: [DynamicTypeSize.large, .xxxLarge])
    func movingDrumBarHasRoom(textSize: DynamicTypeSize) {
        let width = SettingsLayout(size: CGSize(width: 320, height: 744)).contentWidth - 2 * 4
        for drum in DrumType.allCases {
            for position in DrumStaffGeometry.positions {
                let bar = DrumMoveBar(move: DrumStaffMove(drum: drum, start: .line3, position: position), inset: 4)
                let size = UIHostingController(rootView: bar.twoLines.environment(\.dynamicTypeSize, textSize))
                    .sizeThatFits(in: CGSize(width: CGFloat.infinity, height: .infinity))
                #expect(
                    size.width <= width && size.height <= ToyboxMetrics.pillHeight,
                    "\(drum.displayName) to \(position.displayName): \(size)"
                )
            }
        }
    }

    /// Where a colour is painted, in points.
    @MainActor
    private static func bounds(of color: Color, in window: UIWindow) throws -> CGRect? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let source = try #require(image.cgImage)
        let (width, height) = (source.width, source.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let wanted = [red, green, blue].map { Int(($0 * 255).rounded()) }

        // A row counts when much of it has the colour, so blended edges do not.
        let rows = (0..<height).filter { y in
            (0..<width).filter { x in
                (0..<3).allSatisfy { abs(Int(pixels[(y * width + x) * 4 + $0]) - wanted[$0]) <= 2 }
            }.count > width / 8
        }
        guard let first = rows.first, let last = rows.last else { return nil }
        return CGRect(x: 0, y: first, width: width, height: last - first + 1)
    }

    @MainActor
    private static func show(_ screen: some View, _ size: CGSize, in scene: UIWindowScene) -> UIWindow {
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: screen)
        host.safeAreaRegions = []
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        return window
    }

    @MainActor
    private static func save(_ window: UIWindow, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"] else { return }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try image.pngData()?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    @MainActor
    private static func allScrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap { $0 } + allScrollViews(in: $0) }
    }
}
#endif
