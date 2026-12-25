//
//  ServerSongRow.swift
//  Virgo
//
//  One song in the server catalog: its levels and size, and where its download stands.
//

import SwiftUI
import SwiftData

struct ServerSongRow: View {
    let serverSong: ServerSong
    /// The header's arrangement, which the row follows so Songs keeps one set of breakpoints.
    let layout: SongsHeaderLayout
    let downloadState: ServerSongDownloadState?
    /// Starts the download, or starts it again after a failure.
    let onDownload: () -> Void

    /// Fixed, so "duration · size" lines up down the list and a long title is cut.
    private static let titleWidth: CGFloat = 230
    private static let actionWidth: CGFloat = 240
    private static let buttonSide: CGFloat = 52

    @Environment(\.colorScheme) private var colorScheme

    // Chart-derived values, loaded off the render path: faulting `serverSong.charts`
    // during `body` is unsafe (see SwiftDataRelationshipLoader).
    @State private var totalSize = 0
    @State private var availableLevels: Set<Difficulty> = []

    /// What the trailing end of the row shows. The first that applies wins, in this order.
    private enum Status {
        case downloaded
        case downloading(SongDownloadProgress)
        case failed
        case notDownloaded
    }

    private var status: Status {
        if serverSong.isDownloaded { return .downloaded }
        switch downloadState {
        case .downloading(let progress): return .downloading(progress)
        case .failed: return .failed
        case nil: return .notDownloaded
        }
    }

    /// Below 700pt a progress bar or a failure does not fit beside the text.
    private var statusHasItsOwnLine: Bool {
        guard layout == .stacked else { return false }
        switch status {
        case .downloading, .failed: return true
        case .downloaded, .notDownloaded: return false
        }
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let tint = ToyboxSongTint.candy(for: serverSong.songId)
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                ToyboxDrumRing(
                    bpmText: PracticeSettingsService.roundedBPMText(serverSong.bpm), tint: tint, size: .compact
                )
                if layout == .oneLine {
                    titles(theme).frame(width: Self.titleWidth, alignment: .leading)
                    pads
                    Spacer(minLength: 0)
                    details(theme)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        titles(theme)
                        details(theme)
                        pads
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !statusHasItsOwnLine {
                    statusView(theme)
                        .frame(width: layout == .stacked ? nil : Self.actionWidth, alignment: .trailing)
                }
            }
            if statusHasItsOwnLine {
                statusView(theme)
            }
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 20))
        .frame(minHeight: 80)
        .toyboxSlab(
            fill: theme.paleTint(tint),
            outlineColor: theme.tintedCardOutline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: ToyboxMetrics.smallCardRadius,
            shadowOffset: ToyboxMetrics.smallShadow
        )
        .loadServerSongRelationships(for: serverSong) { data in
            totalSize = data.totalSize
            availableLevels = data.availableLevels
        }
        // A container, so the row's identifier does not leak onto its controls.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("serverSongRow-\(serverSong.songId)")
    }

    private func titles(_ theme: ToyboxTheme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(serverSong.title)
                .font(ToyboxType.rubik(17, weight: .extraBold))
                .foregroundStyle(theme.ink)
            Text(serverSong.artist)
                .font(ToyboxType.rubik(13, weight: .medium))
                .foregroundStyle(theme.mutedText)
        }
        .lineLimit(1)
    }

    private var pads: some View {
        ToyboxDifficultyPads(available: availableLevels, compact: layout != .oneLine)
    }

    /// "3:45 · 6.2 MB". The duration is left out when the catalog has none.
    private func details(_ theme: ToyboxTheme) -> some View {
        let duration = serverSong.durationSeconds.map(ServerSongDownloader.formatDuration)
        let size = totalSize > 0
            ? Int64(totalSize).formatted(.byteCount(style: .file, allowedUnits: [.kb, .mb]))
            : nil
        return Text([duration, size].compactMap { $0 }.joined(separator: " · "))
            .font(ToyboxType.rubik(13, weight: .bold))
            .foregroundStyle(theme.mutedText)
            .lineLimit(1)
    }

    @ViewBuilder
    private func statusView(_ theme: ToyboxTheme) -> some View {
        switch status {
        case .notDownloaded:
            ToyboxRoundIconButton(
                systemImage: "arrow.down.to.line",
                accessibilityLabel: "Download \(serverSong.title)",
                diameter: Self.buttonSide,
                prominent: true,
                action: onDownload
            )
        case .downloaded:
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(theme.textOnCandy)
                .frame(width: Self.buttonSide, height: Self.buttonSide)
                .background(Circle().fill(ToyboxCandy.mint.color))
                .accessibilityLabel("\(serverSong.title) downloaded")
        case .downloading(let progress):
            ServerSongProgressView(title: serverSong.title, progress: progress)
        case .failed:
            failure(theme)
        }
    }

    private func failure(_ theme: ToyboxTheme) -> some View {
        HStack(spacing: 10) {
            Label("Download failed", systemImage: "exclamationmark.triangle")
                .font(ToyboxType.rubik(14, weight: .extraBold))
                .foregroundStyle(theme.ink)
            if layout == .stacked { Spacer(minLength: 0) }
            ToyboxOutlineButton("Retry", minHeight: ToyboxMetrics.minTouchTarget, action: onDownload)
                .accessibilityLabel("Retry downloading \(serverSong.title)")
        }
    }
}

/// The only view that follows a download's progress, so a new percentage redraws this alone.
private struct ServerSongProgressView: View {
    let title: String
    @ObservedObject var progress: SongDownloadProgress

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let state = progress.state
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                ToyboxProgressBar(
                    value: Double(state.percentage) / 100, label: "Downloading \(title)", size: .compact
                )
                Text("\(state.percentage)%")
                    .font(ToyboxType.rubik(15, weight: .extraBold))
                    .monospacedDigit()
                    .foregroundStyle(theme.ink)
                    .accessibilityHidden(true) // the bar speaks it
            }
            HStack(spacing: 10) {
                ForEach(state.parts, id: \.self) { part in
                    let isDone = state.finishedParts.contains(part)
                    HStack(spacing: 3) {
                        Image(systemName: isDone ? "checkmark" : "circle")
                        Text(part.rawValue)
                    }
                    .foregroundStyle(isDone ? theme.ink : theme.mutedText)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(part.rawValue) \(isDone ? "downloaded" : "waiting")")
                }
            }
            .font(ToyboxType.rubik(12, weight: .bold))
        }
    }
}
