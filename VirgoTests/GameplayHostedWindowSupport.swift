//
//  GameplayHostedWindowSupport.swift
//  VirgoTests
//
//  Shared full-gameplay hosting utilities for AppKit layout probes.
//

#if os(macOS)
import Testing
import SwiftUI
import AppKit
@testable import Virgo

@MainActor
struct HostedGameplay {
    let window: NSWindow
    let hostingView: NSHostingView<AnyView>
    let scrollView: NSScrollView
}

@MainActor
func hostFullGameplay(
    viewModel: GameplayViewModel,
    viewport: CGSize
) throws -> HostedGameplay {
    let gameplayView = GameplayView(
        chart: viewModel.chart,
        metronome: viewModel.metronome,
        initialViewModel: viewModel
    )
    .environmentObject(viewModel.practiceSettings)
    let hostingView = NSHostingView(rootView: AnyView(gameplayView))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    pumpHostedLayout(hostingView)
    do {
        return HostedGameplay(
            window: window,
            hostingView: hostingView,
            scrollView: try #require(firstHostedScrollView(in: hostingView))
        )
    } catch {
        window.orderOut(nil)
        throw error
    }
}

@MainActor
func pumpHostedLayout(_ hostingView: NSHostingView<AnyView>) {
    let deadline = Date().addingTimeInterval(2)
    var lastSize = CGSize.zero
    var stableReads = 0
    while stableReads < 2, Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        if let scrollView = firstHostedScrollView(in: hostingView),
           scrollView.contentView.bounds.size == lastSize {
            stableReads += 1
        } else {
            stableReads = 0
        }
        lastSize = firstHostedScrollView(in: hostingView)?.contentView.bounds.size ?? .zero
    }
}
#endif
