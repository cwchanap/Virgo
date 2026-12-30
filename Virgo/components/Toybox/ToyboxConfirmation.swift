// Virgo/components/Toybox/ToyboxConfirmation.swift
import SwiftUI

// MARK: - Pure confirmation guard

/// Pure exactly-once confirmation gate for one dialog presentation: a confirm
/// may fire at most once per presentation, dismiss-before-confirm is the
/// fixed order, and disabled confirms mutate nothing. No SwiftUI, no I/O —
/// fully unit-testable.
struct ToyboxConfirmationGuard: Sendable {
    private(set) var hasConfirmed = false

    mutating func reset() {
        hasConfirmed = false
    }

    /// Confirms at most once per presentation. `dismiss` runs strictly before
    /// `onConfirm`. Returns `false` (and calls nothing) when the confirm is
    /// disabled or this presentation already confirmed.
    @discardableResult
    mutating func attemptConfirm(
        isDisabled: Bool,
        dismiss: () -> Void,
        onConfirm: () -> Void
    ) -> Bool {
        guard !isDisabled, !hasConfirmed else { return false }
        hasConfirmed = true
        dismiss()
        onConfirm()
        return true
    }

    /// Cancel/system dismissal: dismisses only, never confirms.
    mutating func cancel(dismiss: () -> Void) {
        dismiss()
    }
}

// MARK: - Confirmation card

/// Toybox confirmation dialog content: title, muted message, and a trailing
/// cancel/confirm row. Stored properties stay internal — `@testable` tests
/// read them to verify what `toyboxConfirmation(...)` forwards. The shared
/// sheet is filled, so the card draws no outline or shadow of its own.
struct ToyboxConfirmationCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let message: String
    let confirmLabel: String
    let cancelLabel: String
    let confirmSystemImage: String?
    let isConfirmDisabled: Bool
    /// Bare cards keep the original card treatment; the shared filled sheet
    /// already supplies the card-coloured surface, so its card drops padding,
    /// outline and shadow.
    let showsCardChrome: Bool
    let confirmAccessibilityIdentifier: String?
    let cancelAccessibilityIdentifier: String?
    let onCancel: () -> Void
    let onConfirm: () -> Void

    init(
        title: String,
        message: String,
        confirmLabel: String,
        cancelLabel: String = "Cancel",
        confirmSystemImage: String? = "trash",
        isConfirmDisabled: Bool = false,
        showsCardChrome: Bool = true,
        confirmAccessibilityIdentifier: String? = nil,
        cancelAccessibilityIdentifier: String? = nil,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.confirmSystemImage = confirmSystemImage
        self.isConfirmDisabled = isConfirmDisabled
        self.showsCardChrome = showsCardChrome
        self.confirmAccessibilityIdentifier = confirmAccessibilityIdentifier
        self.cancelAccessibilityIdentifier = cancelAccessibilityIdentifier
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(ToyboxType.rubik(26, weight: .black))
                .tracking(-0.52)
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
            Text(message)
                .font(ToyboxType.body)
                .foregroundStyle(theme.mutedText)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(message)
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                // Cancel always stays enabled — an unusable cancel is a trap.
                // Widths match toybox-05-song-sheet.html (120/140px) and still
                // expand cleanly for longer localized strings.
                ToyboxOutlineButton(cancelLabel, minWidth: 120, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .toyboxAccessibilityIdentifier(cancelAccessibilityIdentifier)
                ToyboxInkPillButton(confirmLabel, systemImage: confirmSystemImage, minWidth: 140, action: onConfirm)
                    .disabled(isConfirmDisabled)
                    .toyboxAccessibilityIdentifier(confirmAccessibilityIdentifier)
            }
            .padding(.top, 4)
        }
        .padding(showsCardChrome ? 22 : 0)
        .frame(maxWidth: ToyboxMetrics.confirmCardWidth)
        .toyboxSlab(
            fill: theme.card,
            outlineColor: theme.outline,
            outlineWidth: showsCardChrome ? ToyboxMetrics.outlineWidth : 0,
            cornerRadius: ToyboxMetrics.confirmCardRadius,
            shadowOffset: showsCardChrome ? ToyboxMetrics.confirmShadow : ToyboxMetrics.noShadow
        )
    }
}

// MARK: - Presentation modifier

/// Native `.sheet` presentation of `ToyboxConfirmationCard` routed through a
/// `ToyboxConfirmationGuard`, so confirm fires exactly once per presentation
/// and Cancel/Esc/system dismissal never run `onConfirm`.
struct ToyboxConfirmationModifier: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String
    let confirmLabel: String
    let cancelLabel: String
    let confirmSystemImage: String?
    let isConfirmDisabled: Bool
    let confirmAccessibilityIdentifier: String?
    let cancelAccessibilityIdentifier: String?
    /// The presenting container's geometry-driven compact decision.
    let isCompactWidth: Bool
    let onConfirm: () -> Void

    init(
        isPresented: Binding<Bool>,
        title: String,
        message: String,
        confirmLabel: String,
        cancelLabel: String,
        confirmSystemImage: String?,
        isConfirmDisabled: Bool,
        isCompactWidth: Bool = false,
        confirmAccessibilityIdentifier: String? = nil,
        cancelAccessibilityIdentifier: String? = nil,
        onConfirm: @escaping () -> Void
    ) {
        self._isPresented = isPresented
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.confirmSystemImage = confirmSystemImage
        self.isConfirmDisabled = isConfirmDisabled
        self.isCompactWidth = isCompactWidth
        self.confirmAccessibilityIdentifier = confirmAccessibilityIdentifier
        self.cancelAccessibilityIdentifier = cancelAccessibilityIdentifier
        self.onConfirm = onConfirm
    }

    @State private var guardState = ToyboxConfirmationGuard()

    /// The exact card the sheet presents — also the seam tests use to verify
    /// verbatim forwarding of `cancelLabel` / `confirmSystemImage` /
    /// `isConfirmDisabled`.
    func confirmationCard() -> ToyboxConfirmationCard {
        ToyboxConfirmationCard(
            title: title,
            message: message,
            confirmLabel: confirmLabel,
            cancelLabel: cancelLabel,
            confirmSystemImage: confirmSystemImage,
            isConfirmDisabled: isConfirmDisabled,
            showsCardChrome: false,
            confirmAccessibilityIdentifier: confirmAccessibilityIdentifier,
            cancelAccessibilityIdentifier: cancelAccessibilityIdentifier,
            onCancel: { guardState.cancel { isPresented = false } },
            onConfirm: {
                guardState.attemptConfirm(
                    isDisabled: isConfirmDisabled,
                    dismiss: { isPresented = false },
                    onConfirm: onConfirm
                )
            }
        )
    }

    /// What the confirm sheet presents: the card hugging its content when it
    /// fits, scrolling inside the sheet when it does not — so the buttons stay
    /// reachable at accessibility Dynamic Type in a short window. The seam the
    /// sheet presents and hosted tests mount.
    func sheetContent() -> some View {
        ViewThatFits(in: .vertical) {
            confirmationCard()
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical, showsIndicators: false) {
                confirmationCard()
            }
            // A real macOS sheet proposes a few points less than the card's
            // ideal (window chrome/safe-area inset), so ViewThatFits can pick
            // this branch over a hair's overflow and draw a persistent
            // scrollbar over fully visible content (VIRGO-39 CI evidence).
            // Recovering the exact shortfall would pin a system constant, so
            // this branch drops the indicator outright: hosted probes show
            // `.scrollIndicators(.hidden)` leaves the AppKit scroller in
            // place on macOS, while `showsIndicators: false` removes it. The
            // branch exists only for the extreme accessibility-size case,
            // where scrolling is the point.
        }
        // A cancel that reaches the confirm's own content — macOS Escape —
        // is consumed HERE with the Cancel semantics: it dismisses only this
        // confirm and never confirms. Left unconsumed it bubbles out of the
        // confirm's window into the presenting sheet's responder chain, and
        // the same keypress would take the presenting sheet down with it.
        // macOS-only hook (`onExitCommand` is unavailable in iOS); iOS
        // dismissal goes through the system's own interactive-dismiss path.
        #if os(macOS)
        .onExitCommand { guardState.cancel { isPresented = false } }
        #endif
        .onAppear { guardState.reset() }
    }

    func body(content: Content) -> some View {
        content
            .toyboxSheet(isPresented: $isPresented, isCompactWidth: isCompactWidth) {
                sheetContent()
            }
            // Re-presenting must always allow a fresh confirmation, even when
            // the sheet is re-opened without `onAppear` firing again.
            .onChange(of: isPresented) { _, presented in
                if presented {
                    guardState.reset()
                }
            }
    }
}

extension View {
    /// Presents a Toybox confirmation sheet with the exact spec signature.
    /// No general modal manager — native `.sheet` by default.
    func toyboxConfirmation(
        isPresented: Binding<Bool>,
        title: String,
        message: String,
        confirmLabel: String,
        cancelLabel: String = "Cancel",
        confirmSystemImage: String? = "trash",
        isConfirmDisabled: Bool = false,
        isCompactWidth: Bool = false,
        confirmAccessibilityIdentifier: String? = nil,
        cancelAccessibilityIdentifier: String? = nil,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(
            ToyboxConfirmationModifier(
                isPresented: isPresented,
                title: title,
                message: message,
                confirmLabel: confirmLabel,
                cancelLabel: cancelLabel,
                confirmSystemImage: confirmSystemImage,
                isConfirmDisabled: isConfirmDisabled,
                isCompactWidth: isCompactWidth,
                confirmAccessibilityIdentifier: confirmAccessibilityIdentifier,
                cancelAccessibilityIdentifier: cancelAccessibilityIdentifier,
                onConfirm: onConfirm
            )
        )
    }
}
