// VirgoTests/ToyboxFeedbackAndConfirmationTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox feedback and confirmation")
struct ToyboxFeedbackAndConfirmationTests {
    // MARK: - ToyboxConfirmationGuard (pure, all platforms)

    @Test("disabled confirm mutates nothing and stays confirmable once enabled")
    func disabledConfirmIsInert() {
        var events: [String] = []
        var guardState = ToyboxConfirmationGuard()

        let rejected = guardState.attemptConfirm(
            isDisabled: true,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )

        #expect(!rejected)
        #expect(events.isEmpty)
        #expect(!guardState.hasConfirmed)

        // The disabled attempt must not latch: once enabled, confirm succeeds.
        let accepted = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )
        #expect(accepted)
        #expect(events == ["dismiss", "confirm"])
        #expect(guardState.hasConfirmed)
    }

    @Test("cancel dismisses without confirming")
    func cancelOnlyDismisses() {
        var events: [String] = []
        var guardState = ToyboxConfirmationGuard()

        guardState.cancel(dismiss: { events.append("dismiss") })

        #expect(events == ["dismiss"])
        #expect(!guardState.hasConfirmed)
    }

    @Test("valid confirm returns true, dismisses strictly before confirming, latches")
    func validConfirmOrderAndLatch() {
        var events: [String] = []
        var guardState = ToyboxConfirmationGuard()

        let confirmed = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )

        #expect(confirmed)
        #expect(events == ["dismiss", "confirm"], "dismiss must run strictly before onConfirm")
        #expect(guardState.hasConfirmed)
    }

    @Test("second confirm in the same presentation is rejected")
    func duplicateConfirmExactlyOnce() {
        var events: [String] = []
        var guardState = ToyboxConfirmationGuard()

        let first = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )
        let second = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )

        #expect(first)
        #expect(!second)
        #expect(events == ["dismiss", "confirm"], "exactly-once guarantee violated: \(events)")
    }

    @Test("reset allows a fresh confirmation exactly once")
    func rePresentationAfterReset() {
        var events: [String] = []
        var guardState = ToyboxConfirmationGuard()

        let first = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )
        #expect(first)
        guardState.reset()

        let second = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )
        #expect(second)
        #expect(events == ["dismiss", "confirm", "dismiss", "confirm"])
        let thirdAttempt = guardState.attemptConfirm(
            isDisabled: false,
            dismiss: { events.append("dismiss") },
            onConfirm: { events.append("confirm") }
        )
        #expect(!thirdAttempt)
        #expect(events == ["dismiss", "confirm", "dismiss", "confirm"])
    }

    // MARK: - Modifier/forwarding seam

    @Test("confirmation card defaults match the spec")
    func cardDefaultsMatchSpec() throws {
        // Exercise the production `View.toyboxConfirmation(...)` extension,
        // omitting `cancelLabel`, `confirmSystemImage` and `isConfirmDisabled`
        // so the extension's own defaults are what gets forwarded to the card.
        let modified = EmptyView().toyboxConfirmation(
            isPresented: .constant(false),
            title: "Delete song?",
            message: "This removes the song from your library.",
            confirmLabel: "Delete",
            onConfirm: {}
        )
        let modifierChild = Mirror(reflecting: modified).children.first { $0.label == "modifier" }
        let confirmation = try #require(
            modifierChild?.value as? ToyboxConfirmationModifier,
            "toyboxConfirmation(...) must wrap content in ToyboxConfirmationModifier"
        )
        #expect(confirmation.cancelLabel == "Cancel")
        #expect(confirmation.isConfirmDisabled == false)
        #expect(confirmation.isCompactWidth == false)

        let card = confirmation.confirmationCard()
        #expect(card.cancelLabel == "Cancel")
        #expect(card.isConfirmDisabled == false)
        #expect(card.confirmSystemImage == "trash")
        #expect(card.showsCardChrome == false, "the filled sheet supplies the confirm's card surface")
        let bareCard = ToyboxConfirmationCard(
            title: "Delete song?", message: "This removes the song from your library.", confirmLabel: "Delete",
            onCancel: {}, onConfirm: {}
        )
        #expect(bareCard.showsCardChrome, "bare construction keeps its card chrome")
    }

    @Test("modifier forwards cancelLabel, confirmSystemImage and isConfirmDisabled verbatim")
    func modifierForwardsValuesVerbatim() {
        func card(
            cancelLabel: String,
            confirmSystemImage: String?,
            isConfirmDisabled: Bool
        ) -> ToyboxConfirmationCard {
            ToyboxConfirmationModifier(
                isPresented: .constant(false),
                title: "Delete song?",
                message: "This removes the song from your library.",
                confirmLabel: "Delete",
                cancelLabel: cancelLabel,
                confirmSystemImage: confirmSystemImage,
                isConfirmDisabled: isConfirmDisabled,
                onConfirm: {}
            )
            .confirmationCard()
        }

        let custom = card(
            cancelLabel: "Keep song",
            confirmSystemImage: "arrow.clockwise",
            isConfirmDisabled: true
        )
        #expect(custom.cancelLabel == "Keep song")
        #expect(custom.confirmSystemImage == "arrow.clockwise")
        #expect(custom.isConfirmDisabled == true)
        #expect(custom.confirmLabel == "Delete")
        #expect(custom.title == "Delete song?")
        #expect(custom.message == "This removes the song from your library.")

        // A nil symbol (non-trash confirmations) forwards as nil, not "trash".
        let noSymbol = card(cancelLabel: "Cancel", confirmSystemImage: nil, isConfirmDisabled: false)
        #expect(noSymbol.confirmSystemImage == nil)
    }

#if os(macOS)
    // MARK: - Hosted renders (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("confirmation card enabled and disabled renders are distinct bitmaps")
    func confirmationCardDisabledRenderDiffers() throws {
        let size = CGSize(width: 520, height: 280)
        func card(disabled: Bool) -> some View {
            ToyboxConfirmationCard(
                title: "Delete song?",
                message: "This removes the song and its audio from your library.",
                confirmLabel: "Delete",
                isConfirmDisabled: disabled,
                onCancel: {},
                onConfirm: {}
            )
            .padding(30)
            .frame(width: size.width, height: size.height)
            .toyboxSurface()
        }
        let enabled = try rasterizeHostedView(card(disabled: false), size: size, colorScheme: .light)
        let disabled = try rasterizeHostedView(card(disabled: true), size: size, colorScheme: .light)
        #expect(
            differingPixelFraction(enabled, disabled) > 0.005,
            "disabled confirm pill must render differently from the enabled pill"
        )
    }

    // MARK: - Hosted accessibility

    @MainActor
    @Test("hosted accessibility exposes alert, empty state and confirmation labels")
    func hostedAccessibilityExposesLabels() {
        let viewport = CGSize(width: 1040, height: 640)
        let dump = hostedAccessibilityLabels(of: Self.feedbackCanvas(), viewport: viewport)
        let expected = [
            "Chart conflict",
            "A chart for this slot already exists.",
            "Try again",
            "No songs yet",
            "Browse server",
            "Delete song?",
            "Cancel",
            "Keep song",
            "Delete"
        ]
        for label in expected {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }

    /// Alert bar, empty-state card and the default/custom confirmation cards,
    /// all carrying the labels the test asserts.
    @MainActor
    private static func feedbackCanvas() -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ToyboxAlertBar(
                title: "Chart conflict",
                message: "A chart for this slot already exists.",
                actionLabel: "Try again",
                onAction: {}
            )
            ToyboxEmptyStateCard(
                title: "No songs yet",
                message: "Import a DTX or browse the server catalog.",
                systemImage: "music.note",
                actionLabel: "Browse server",
                onAction: {}
            )
            HStack(alignment: .top, spacing: 20) {
                ToyboxConfirmationCard(
                    title: "Delete song?",
                    message: "This removes the song from your library.",
                    confirmLabel: "Delete",
                    onCancel: {},
                    onConfirm: {}
                )
                ToyboxConfirmationCard(
                    title: "Delete song?",
                    message: "This removes the song from your library.",
                    confirmLabel: "Delete",
                    cancelLabel: "Keep song",
                    onCancel: {},
                    onConfirm: {}
                )
            }
        }
        .padding(24)
        .frame(width: 1040, height: 640, alignment: .topLeading)
        .toyboxSurface()
    }

#if DEBUG
    // MARK: - Feedback gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 1200)

    @MainActor
    @Test("feedback gallery renders light and dark and writes labeled PNGs")
    func feedbackGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("feedback-light.png")
        let darkURL = directory.appendingPathComponent("feedback-dark.png")
        let light = try Self.renderGallery(colorScheme: .light, outputURL: lightURL)
        let dark = try Self.renderGallery(colorScheme: .dark, outputURL: darkURL)

        // Nothing clips: all four 1px border edges are pure resolved ground
        // in BOTH schemes when content fits.
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let groundPixel = bitmap.pixel(at: 0)
            #expect(
                Self.borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) feedback gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = bitmap.count { channelDelta($0, background) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "feedback gallery light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    /// The gallery section with outer 20pt shadow clearance and an infinite
    /// ground-filled frame, so edge checks compare ground to ground.
    @MainActor
    private static func renderGallery(
        colorScheme: ColorScheme,
        outputURL: URL
    ) throws -> RasterBitmap {
        try rasterizeHostedView(
            ToyboxFeedbackGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: colorScheme,
            outputURL: outputURL
        )
    }

    /// The four 1px canvas border edges: top and bottom rows, left and right columns.
    private static func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
        var pixels: [RasterPixel] = []
        let lastRowIndex = (bitmap.height - 1) * bitmap.width
        for x in 0..<bitmap.width {
            pixels.append(bitmap.pixel(at: x))
            pixels.append(bitmap.pixel(at: lastRowIndex + x))
        }
        for y in 0..<bitmap.height {
            pixels.append(bitmap.pixel(at: y * bitmap.width))
            pixels.append(bitmap.pixel(at: y * bitmap.width + bitmap.width - 1))
        }
        return pixels
    }

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    private static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
#endif // DEBUG
#endif // os(macOS)
}

#if os(macOS)
/// Empty-state action identifier coverage lives in its own suite so the
/// feedback suite stays under the type-body lint limit.
@Suite("Toybox empty state card")
@MainActor
struct ToyboxEmptyStateCardTests {
    @Test("empty-state card action identifier is applied only when set")
    func emptyStateActionIdentifierIsOptional() {
        let view = VStack(alignment: .leading, spacing: 16) {
            ToyboxEmptyStateCard(
                title: "Primary card",
                message: "Primary action card.",
                systemImage: "music.note",
                actionLabel: "Primary action",
                actionStyle: .primary,
                actionAccessibilityIdentifier: "primaryEmptyAction",
                onAction: {}
            )
            ToyboxEmptyStateCard(
                title: "Outline card",
                message: "Outline action card.",
                actionLabel: "Outline action",
                actionStyle: .outline,
                actionAccessibilityIdentifier: "outlineEmptyAction",
                onAction: {}
            )
            ToyboxEmptyStateCard(
                title: "Default card",
                message: "Default action card.",
                actionLabel: "Default action",
                onAction: {}
            )
        }
        .padding(20)
        .frame(width: 720, height: 480, alignment: .topLeading)
        .toyboxSurface()

        let frames = hostedAccessibilityFramesAndWindow(
            of: view,
            viewport: CGSize(width: 720, height: 480)
        ).frames
        #expect(frames.contains { $0.identifier == "primaryEmptyAction" && $0.label == "Primary action" })
        #expect(frames.contains { $0.identifier == "outlineEmptyAction" && $0.label == "Outline action" })
        let defaultAction = frames.first { $0.label == "Default action" }
        #expect(defaultAction != nil)
        #expect(defaultAction?.identifier.isEmpty == true)
    }

    @Test("empty-state card puts its action under the text when there is no room beside it")
    func emptyStateActionStacksWhenNarrow() throws {
        let message = "Check the spelling, or look on the server."
        func frames(width: CGFloat) throws -> (message: CGRect, action: CGRect) {
            let view = ToyboxEmptyStateCard(
                title: "No songs match “polka”",
                message: message,
                systemImage: "magnifyingglass",
                actionLabel: "Clear search",
                actionStyle: .outline,
                onAction: {}
            )
            .frame(width: width, height: 400, alignment: .top)
            .toyboxSurface()
            let found = hostedAccessibilityFramesAndWindow(
                of: view,
                viewport: CGSize(width: width, height: 400)
            ).frames
            return (
                try #require(found.first { $0.label == message }).frame,
                try #require(found.first { $0.label == "Clear search" }).frame
            )
        }

        // AX frames have a bottom-left origin: a smaller maxY is lower.
        let wide = try frames(width: 620)
        #expect(wide.action.minX >= wide.message.maxX)
        let narrow = try frames(width: 343)
        #expect(narrow.action.maxY <= narrow.message.minY)
    }
}

/// `.card` chip coverage lives in its own suite so the feedback suite stays
/// under the type-body lint limit. The header tempo chip uses `.card`.
@Suite("Toybox card chip")
@MainActor
struct ToyboxCardChipTests {
    @Test("card chip fills with theme.card and ink text in light and dark")
    func cardChipRendersCardFillInBothSchemes() throws {
        let size = CGSize(width: 180, height: 64)
        func render(_ scheme: ColorScheme) throws -> RasterBitmap {
            try rasterizeHostedView(
                ToyboxChip("140 BPM", style: .card)
                    .padding(12)
                    .frame(width: size.width, height: size.height)
                    .toyboxSurface(),
                size: size,
                colorScheme: scheme
            )
        }
        let light = try render(.light)
        let dark = try render(.dark)
        assertCardChipColors(
            light,
            label: "light",
            card: RasterPixel(red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0xFF),
            ink: RasterPixel(red: 0x17, green: 0x13, blue: 0x1F, alpha: 0xFF)
        )
        assertCardChipColors(
            dark,
            label: "dark",
            card: RasterPixel(red: 0x2C, green: 0x25, blue: 0x42, alpha: 0xFF),
            ink: RasterPixel(red: 0xF7, green: 0xF3, blue: 0xFF, alpha: 0xFF)
        )
        #expect(
            differingPixelFraction(light, dark) > 0.05,
            "card chip light and dark renders must differ"
        )
    }

    private func assertCardChipColors(
        _ bitmap: RasterBitmap,
        label: String,
        card: RasterPixel,
        ink: RasterPixel
    ) {
        let cardPixels = bitmap.count { channelDelta($0, card) <= 6 }
        let inkPixels = bitmap.count { channelDelta($0, ink) <= 6 }
        #expect(cardPixels > 500, "\(label) card chip must fill with theme.card (got \(cardPixels))")
        #expect(inkPixels > 10, "\(label) card chip text must render in theme.ink (got \(inkPixels))")
    }
}
#endif

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxActionsTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}
#endif
