//
//  SettingsView.swift
//  Virgo
//
//  The Settings screen: three sections, and the open one beside or instead of them.
//

import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case input
    case drumNotation
    case appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .input: return "Input"
        case .drumNotation: return "Drum notation"
        case .appearance: return "Appearance"
        }
    }

    var systemImage: String {
        switch self {
        case .input: return "keyboard"
        case .drumNotation: return "music.note"
        case .appearance: return "circle.lefthalf.filled"
        }
    }

    var candy: ToyboxCandy {
        switch self {
        case .input: return .mint
        case .drumNotation: return .pink
        case .appearance: return .sun
        }
    }

    var accessibilityIdentifier: String { "settings.\(rawValue)" }
}

struct SettingsView: View {
    typealias MakeInput = @MainActor (SettingsLayout, _ onBack: @escaping () -> Void) -> InputSettingsView

    @State private var section: SettingsSection
    /// At narrow width: the detail instead of the list.
    @State private var showsDetail: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let userDefaults: UserDefaults
    private let move: DrumStaffMove?
    private let makeInput: MakeInput

    /// The parameters are for previews and tests.
    init(
        section: SettingsSection = .input,
        showsDetail: Bool = false,
        userDefaults: UserDefaults = .standard,
        move: DrumStaffMove? = nil,
        makeInput: MakeInput? = nil
    ) {
        _section = State(initialValue: section)
        _showsDetail = State(initialValue: showsDetail)
        self.userDefaults = userDefaults
        self.move = move
        self.makeInput = makeInput ?? {
            InputSettingsView(layout: $0, userDefaults: userDefaults, onBack: $1)
        }
    }

    var body: some View {
        GeometryReader { area in
            screen(SettingsLayout(size: area.size, textSize: dynamicTypeSize))
        }
        .toyboxSurface()
    }

    private func screen(_ layout: SettingsLayout) -> some View {
        // The list includes the margins, so its scroll view does not cut off shadows.
        let listInset: CGFloat = 8
        return VStack(alignment: .leading, spacing: 0) {
            // At narrow width the open section has its own header.
            if layout.isSplit || !showsDetail {
                ToyboxScreenHeader(title: "Settings", isNarrow: layout.hasCompactHeader)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(EdgeInsets(
                        top: layout.top, leading: layout.side, bottom: layout.headerSpacing, trailing: layout.side
                    ))
            }
            ToyboxListDetailFrame(
                selection: Binding(get: { section }, set: { section = $0 ?? section }),
                showsDetail: $showsDetail,
                listWidth: layout.side + layout.listWidth + listInset,
                columnSpacing: layout.columnSpacing - listInset
            ) { select in
                let margins = EdgeInsets(
                    top: 0, leading: layout.side, bottom: layout.bottom,
                    trailing: layout.isSplit ? listInset : layout.side
                )
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 10) {
                        rows(layout, select: select)
                        // One set of confetti per screen: Appearance has room for it in its detail.
                        if !(layout.isSplit && section == .appearance) { confetti }
                    }
                    .padding(margins)
                    ScrollView { rows(layout, select: select).padding(margins) }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } detail: { section in
                detail(section, layout)
                    .padding(.trailing, layout.isSplit ? layout.side : 0)
                    .padding(.bottom, layout.isSplit ? layout.bottom : 0)
            } emptyDetail: {
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rows(
        _ layout: SettingsLayout, select: @escaping (SettingsSection) -> Void
    ) -> some View {
        VStack(spacing: 10) {
            ForEach(SettingsSection.allCases) { item in
                ToyboxSelectableRow(
                    title: item.title,
                    isSelected: layout.isSplit && item == section,
                    onActivate: { select(item) },
                    leading: { iconTile(item) }
                )
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier(item.accessibilityIdentifier)
            }
        }
    }

    /// Only where there is room for it. It asks for none, so it never makes the rows scroll.
    private var confetti: some View {
        GeometryReader { room in
            if room.size.height >= 180 { ToyboxConfetti() }
        }
        .frame(minHeight: 0, idealHeight: 0, maxHeight: .infinity)
    }

    private func iconTile(_ section: SettingsSection) -> some View {
        Image(systemName: section.systemImage)
            .font(.system(size: 19, weight: .bold))
            .foregroundStyle(ToyboxTheme.light.textOnCandy)
            .frame(width: 44, height: 44)
            .background(section.candy.color, in: RoundedRectangle(cornerRadius: 14, style: .circular))
    }

    @ViewBuilder
    private func detail(_ section: SettingsSection, _ layout: SettingsLayout) -> some View {
        let onBack = { showsDetail = false }
        switch section {
        case .input:
            makeInput(layout, onBack)
        case .drumNotation:
            DrumNotationSettingsView(layout: layout, userDefaults: userDefaults, move: move, onBack: onBack)
        case .appearance:
            AppearanceSettingsView(layout: layout, onBack: onBack)
        }
    }
}

#if DEBUG
#Preview("Settings - Light") {
    SettingsView().frame(width: 1280, height: 744).preferredColorScheme(.light)
}

#Preview("Settings - Dark") {
    SettingsView(section: .drumNotation).frame(width: 1280, height: 744).preferredColorScheme(.dark)
}
#endif
