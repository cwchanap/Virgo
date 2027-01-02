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
        for (drum, position) in [(DrumType.hiHatPedal, GameplayLayout.NotePosition.belowLine2), (.snare, .belowLine2)] {
            try render(
                "moving-320-\(drum.storageKey)", CGSize(width: 320, height: 744), .drumNotation,
                move: DrumStaffMove(drum: drum, start: .line3, position: position)
            )
        }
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

    /// All bars in one tall host. A text that is cut off or shrunk is narrower than it is by itself.
    @Test("the bar shows the whole name of every drum and position", arguments: [320, 390] as [CGFloat])
    func barIsReadable(width: CGFloat) throws {
        func length(_ text: String, _ size: CGFloat, _ weight: ToyboxFontWeight) -> CGFloat {
            NSHostingView(rootView: Text(text).font(ToyboxType.rubik(size, weight: weight))).fittingSize.width
        }
        let inside = SettingsLayout(size: CGSize(width: width, height: 744)).contentWidth
        let bars = DrumType.allCases.flatMap { drum in
            DrumStaffGeometry.positions.map { DrumStaffMove(drum: drum, start: .line3, position: $0) }
        }
        let session = HostedAccessibilitySession(
            of: VStack(spacing: 0) {
                ForEach(bars.indices, id: \.self) { DrumMoveBar(move: bars[$0], inset: 4).frame(height: 48) }
            },
            viewport: CGSize(width: inside, height: 48 * CGFloat(bars.count))
        )
        defer { session.close() }
        let window = session.hostingWindowFrame
        let elements = session.frames()

        for (index, bar) in bars.enumerated() {
            let row = CGRect(
                x: window.minX, y: window.maxY - 48 * CGFloat(index + 1), width: inside, height: 48
            )
            let (name, target) = (bar.drum.displayName, bar.position.displayName)
            for (text, sizes) in [
                (name, [length(name, 16, .extraBold), length(name, 14, .extraBold)]),
                (target, [length(target, 14, .bold)])
            ] {
                let shown = try #require(
                    elements.first { [$0.label, $0.value].contains(text) && row.contains($0.frame) },
                    "\(name) to \(target)"
                )
                let isWhole = sizes.contains { abs($0 - shown.frame.width) < 1 }
                #expect(isWhole, "\(name) to \(target): “\(text)” is \(shown.frame.width) instead of \(sizes)")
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
