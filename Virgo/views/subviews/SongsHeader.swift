//
//  SongsHeader.swift
//  Virgo
//

import SwiftUI

/// Which list the Songs screen shows.
enum SongsSource: Hashable {
    case downloaded
    case server
}

/// The Songs screen header: title, Downloaded / Server switch with counts,
/// Server refresh and search.
struct SongsHeader: View {
    let layout: SongsHeaderLayout
    @Binding var source: SongsSource
    @Binding var searchText: String
    let downloadedCount: Int
    let serverCount: Int
    let isRefreshing: Bool
    let onRefresh: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        switch layout {
        case .oneLine:
            HStack(spacing: 16) {
                title
                Spacer(minLength: 0)
                sourceSwitch
                searchPill(prompt: "Search songs")
                    .frame(width: 250)
            }
        case .twoLines:
            VStack(alignment: .leading, spacing: 16) {
                title
                HStack(spacing: 16) {
                    sourceSwitch
                    Spacer(minLength: 0)
                    searchPill(prompt: "Search songs")
                        .frame(maxWidth: 320)
                }
            }
        case .stacked:
            VStack(alignment: .leading, spacing: 12) {
                title
                searchPill(prompt: "Search songs or artists")
                sourceSwitch
            }
        }
    }

    private var title: some View {
        let compact = layout == .stacked
        return HStack(spacing: compact ? 10 : 14) {
            ToyboxSticker.virgo(compact: compact)
            Text("Pick a beat")
                .font(ToyboxType.rubik(compact ? 26 : 40, weight: .black))
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var sourceSwitch: some View {
        HStack(spacing: 12) {
            ToyboxSegmentedControl(
                selection: $source,
                options: [
                    ToyboxSegmentOption(
                        value: .downloaded,
                        label: "Downloaded \(downloadedCount)",
                        accessibilityIdentifier: "songsSource.downloaded"
                    ),
                    ToyboxSegmentOption(
                        value: .server,
                        label: "Server \(serverCount)",
                        accessibilityIdentifier: "songsSource.server"
                    )
                ],
                accessibilityLabel: "Song source"
            )
            if source == .server {
                ToyboxRoundIconButton(
                    systemImage: "arrow.clockwise",
                    accessibilityLabel: "Refresh server songs",
                    diameter: 56,
                    action: onRefresh
                )
                .accessibilityIdentifier("refreshServerSongsButton")
                .disabled(isRefreshing)
            }
        }
    }

    private func searchPill(prompt: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.ink)
                .accessibilityHidden(true)

            TextField(prompt, text: $searchText)
                .textFieldStyle(.plain)
                .font(ToyboxType.rubik(16, weight: .medium))
                .foregroundStyle(theme.ink)
                .accessibilityLabel("Search songs")
                .accessibilityIdentifier("searchField")

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.mutedText)
                        .frame(width: ToyboxMetrics.minTouchTarget, height: ToyboxMetrics.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search text")
                .accessibilityIdentifier("clearSearchButton")
                #if os(macOS)
                .help("Clear search text")
                #endif
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, searchText.isEmpty ? 18 : 4)
        .frame(minHeight: 52)
        .toyboxSlab(
            fill: theme.card,
            outlineColor: theme.outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 26,
            shadowOffset: ToyboxMetrics.noShadow
        )
    }
}
