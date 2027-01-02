//
//  SettingsScreenRenderTests.swift
//  VirgoTests
//
//  Renders of the Settings screen for the boards of VIRGO-44, and that everything fits.
//  Sizes are the space above the dock.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Settings screen renders", .serialized)
@MainActor
struct SettingsScreenRenderTests {
    private static let wide = CGSize(width: 1280, height: 744)
    private static let macWindow = CGSize(width: 1024, height: 452)
    private static let portrait = CGSize(width: 834, height: 1106)
    private static let narrow = CGSize(width: 390, height: 756)
    private static let snareMove = DrumStaffMove(drum: .snare, start: .line3, position: .spaceBetween3And4)

    /// The screen over settings of its own.
    private func withScreen(
        _ size: CGSize, _ section: SettingsSection, showsDetail: Bool = true, move: DrumStaffMove? = nil,
        _ body: (HostedAccessibilitySession) throws -> Void
    ) rethrows {
        let (input, userDefaults, suite) = TestInputSettingsManager.makeIsolated(
            suiteName: "SettingsScreenRenderTests.\(UUID().uuidString)"
        )
        defer { userDefaults.removePersistentDomain(forName: suite) }
        let session = HostedAccessibilitySession(
            of: SettingsView(
                section: section, showsDetail: showsDetail, userDefaults: userDefaults, move: move,
                makeInput: {
                    InputSettingsView(layout: $0, onBack: $1, settingsManager: input, monitorsHardware: false)
                }
            )
            .defaultAppStorage(userDefaults)
            .appThemeRoot(),
            viewport: size
        )
        defer { session.close() }
        try body(session)
    }

    private func render(
        _ name: String, _ size: CGSize, _ section: SettingsSection, showsDetail: Bool = true,
        move: DrumStaffMove? = nil
    ) throws {
        try withScreen(size, section, showsDetail: showsDetail, move: move) { session in
            for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                let file = "settings-\(name)-\(suffix).png"
                try session.snapshot(
                    to: SongSheetHostedSupport.artifactDirectory().appendingPathComponent(file), colorScheme: scheme
                )
            }
        }
    }

    @Test("the boards at every size")
    func boards() throws {
        try render("update-moving-1280", Self.wide, .drumNotation, move: Self.snareMove)
        try render("1-rest-1280", Self.wide, .drumNotation)
        try render("3-appearance-1280", Self.wide, .appearance)
        try render("4-input-1280", Self.wide, .input)
        try render("5-mac-window-rest", Self.macWindow, .drumNotation)
        try render("5-mac-window-moving", Self.macWindow, .drumNotation, move: Self.snareMove)
        try render("5-mac-window-appearance", Self.macWindow, .appearance)
        for (name, size) in [("6-portrait", Self.portrait), ("7-390", Self.narrow)] {
            for section in SettingsSection.allCases {
                try render("\(name)-\(section.rawValue)", size, section)
            }
            try render("\(name)-moving", size, .drumNotation, move: Self.snareMove)
        }
        try render("7-390-list", Self.narrow, .input, showsDetail: false)
    }

    private static func drums(
        in elements: [HostedAccessibilityElementFrameInfo]
    ) -> [HostedAccessibilityElementFrameInfo] {
        elements.filter { $0.identifier.hasPrefix("drumStaff-") }
    }

    @Test("in the default Mac window Appearance and the staff need no scrolling, also while a drum moves")
    func macWindowNeedsNoScrolling() throws {
        try withScreen(Self.macWindow, .appearance) { session in
            let scroll = try #require(session.scrollGeometry())
            #expect(scroll.contentHeight <= scroll.viewportHeight + 0.5, "\(scroll)")
        }
        for move in [nil, Self.snareMove] {
            try withScreen(Self.macWindow, .drumNotation, move: move) { session in
                let scroll = try #require(session.scrollGeometry())
                #expect(scroll.contentHeight <= scroll.viewportHeight + 0.5, "\(scroll)")
                #expect(Self.drums(in: session.frames()).count == 10)
            }
        }
    }

    /// The sweep finds the lowest window with the bar under the staves for every width. Where that height
    /// changes is where it is tightest, so only those windows are mounted, and the ones just too low for it.
    @Test("the bar of a moving drum never needs scrolling, whatever the window")
    func barIsInSight() throws {
        func hasRoom(_ width: Int, _ height: Int) -> Bool {
            SettingsLayout(size: CGSize(width: width, height: height)).hasRoomUnderStaves
        }
        let lowest = try (800...1300).map { width in
            (width: width, height: try #require((400...1200).first { hasRoom(width, $0) }, "\(width)pt"))
        }
        let tightest = lowest.indices.filter { index in
            index == 0 || index == lowest.count - 1
                || lowest[index - 1].height != lowest[index].height || lowest[index + 1].height != lowest[index].height
        }.map { lowest[$0] }
        #expect(tightest.count <= 8, "\(tightest)")

        for (width, lowest) in tightest {
            for height in [lowest, lowest - 1] {
                let size = CGSize(width: width, height: height)
                try withScreen(size, .drumNotation, move: Self.snareMove) { session in
                    let bar = try #require(
                        session.frames().first { $0.value == "Third space" || $0.label == "Third space" }
                    )
                    #expect(session.hostingWindowFrame.contains(bar.frame), "\(size): \(bar.frame)")
                    guard height == lowest else { return }
                    let scroll = try #require(session.scrollGeometry())
                    #expect(scroll.contentHeight <= scroll.viewportHeight + 0.5, "\(size): \(scroll)")
                }
            }
        }
    }

    /// The scroll view reaches the bottom of the narrow screen, so its height tells where it cuts off.
    @Test("the scroll view does not cut off the hint above the staves", arguments: [390, 520] as [CGFloat])
    func hintIsWhole(width: CGFloat) throws {
        try withScreen(CGSize(width: width, height: 756), .drumNotation) { session in
            let hint = try #require(
                session.frames().first { [$0.label, $0.value].contains("Drag a drum up or down.") }
            )
            let scroll = try #require(session.scrollGeometry())
            #expect(hint.frame.maxY <= session.hostingWindowFrame.minY + scroll.viewportHeight + 0.01)
        }
    }

    @Test("everything fits at every width", arguments: [320, 430, 520, 799, 800, 1180] as [CGFloat])
    func fits(width: CGFloat) throws {
        let size = CGSize(width: width, height: 744)
        try render("fit-\(Int(width))", size, .drumNotation, move: Self.snareMove)
        try withScreen(size, .drumNotation, move: Self.snareMove) { session in
            let bar = try #require(session.frames().first { $0.value == "Third space" || $0.label == "Third space" })
            #expect(session.hostingWindowFrame.contains(bar.frame), "the bar needs scrolling: \(bar.frame)")
        }
        for section in SettingsSection.allCases {
            for showsDetail in [true, false] {
                try withScreen(size, section, showsDetail: showsDetail) { session in
                    let window = session.hostingWindowFrame
                    let elements = session.frames()
                    for element in elements {
                        #expect(
                            element.frame.minX >= window.minX - 0.5 && element.frame.maxX <= window.maxX + 0.5,
                            "\(section) \(element.label)\(element.value) is \(element.frame) in \(window)"
                        )
                    }
                    guard section == .drumNotation, showsDetail || width >= 800 else { return }
                    let drums = Self.drums(in: elements)
                    #expect(drums.count == 10)
                    for (index, drum) in drums.enumerated() {
                        #expect(drum.frame.width >= 43.9 && drum.frame.height >= 43.9, "\(drum.label): \(drum.frame)")
                        for other in drums[..<index] {
                            let overlap = drum.frame.intersection(other.frame)
                            #expect(overlap.isNull || min(overlap.width, overlap.height) < 0.1)
                        }
                    }
                }
            }
        }
    }
}
#endif
