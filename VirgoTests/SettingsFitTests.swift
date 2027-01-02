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

                let window = UIWindow(windowScene: scene)
                defer { window.isHidden = true }
                window.frame = CGRect(origin: .zero, size: size)
                let host = UIHostingController(rootView: screen)
                host.safeAreaRegions = []
                window.rootViewController = host
                window.makeKeyAndVisible()
                window.layoutIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))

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
