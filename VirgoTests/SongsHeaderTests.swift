//
//  SongsHeaderTests.swift
//  VirgoTests
//
//  The Songs header at real widths, where the Server source adds the refresh button.
//

import Foundation
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
@Suite("Songs header", .serialized)
@MainActor
struct SongsHeaderTests {
    private func frames(width: CGFloat) -> [HostedAccessibilityElementFrameInfo] {
        let viewport = CGSize(width: width, height: 220)
        let header = SongsHeader(
            layout: SongsHeaderLayout.forWidth(width),
            source: .constant(.server),
            searchText: .constant(""),
            downloadedCount: 12,
            serverCount: 120,
            isRefreshing: false,
            onRefresh: {}
        )
        .padding(.horizontal, SongsGrid.sidePadding)
        .frame(width: viewport.width, height: viewport.height, alignment: .top)
        return hostedAccessibilityFramesAndWindow(of: header, viewport: viewport).frames
    }

    private func titleWidth(in frames: [HostedAccessibilityElementFrameInfo]) throws -> CGFloat {
        try #require(frames.first { $0.value == "Pick a beat" || $0.label == "Pick a beat" }).frame.width
    }

    @Test(
        "with Server selected the switch stays on one row and the title is whole",
        arguments: [744.0, 1040.0, 1080.0]
    )
    func serverHeaderFits(width: CGFloat) async throws {
        try await TestSetup.withTestSetup {
            let wholeTitle = try titleWidth(in: frames(width: 2000))
            let frames = frames(width: width)
            let downloaded = try #require(frames.first { $0.identifier == "songsSource.downloaded" })
            let server = try #require(frames.first { $0.identifier == "songsSource.server" })

            #expect(downloaded.frame.midY == server.frame.midY, "the switch wrapped")
            #expect(try titleWidth(in: frames) >= wholeTitle - 1, "the title is cut")
        }
    }

    @Test("on two lines the search field takes its full width before the gap does")
    func twoLineSearchFieldIsFullWidth() async throws {
        try await TestSetup.withTestSetup {
            let search = try #require(frames(width: 1000).first { $0.identifier == "searchField" })
            #expect(search.frame.width >= 319, "got \(search.frame.width)")
        }
    }

    @Test("the refresh button refreshes once per press")
    func refreshButtonRefreshes() async throws {
        try await TestSetup.withTestSetup {
            var refreshes = 0
            let viewport = CGSize(width: 1210, height: 120)
            let header = SongsHeader(
                layout: .oneLine,
                source: .constant(.server),
                searchText: .constant(""),
                downloadedCount: 12,
                serverCount: 120,
                isRefreshing: false,
                onRefresh: { refreshes += 1 }
            )
            let session = HostedAccessibilitySession(of: header, viewport: viewport)
            defer { session.close() }

            #expect(session.press(targetLabel: "Refresh server songs").accepted)
            #expect(refreshes == 1)
        }
    }

    /// The pill is 52pt tall and its text line about 20pt: all of it must take the click.
    @Test("a click on the search pill outside its text focuses the field")
    func wholeSearchPillFocuses() async throws {
        try await TestSetup.withTestSetup {
            let viewport = CGSize(width: 1210, height: 120)
            let header = SongsHeader(
                layout: .oneLine,
                source: .constant(.downloaded),
                searchText: .constant(""),
                downloadedCount: 12,
                serverCount: 120,
                isRefreshing: false,
                onRefresh: {}
            )
            .frame(width: viewport.width, height: viewport.height)

            try withMountedWindow(of: header, viewport: viewport) { window in
                let content = try #require(window.contentView)
                // The field reports the whole pill's frame.
                let pill = try #require(
                    hostedAccessibilityFrames(in: window, hostingView: content)
                        .first { $0.identifier == "searchField" }
                ).frame
                #expect(pill.height == 52)
                // Never click the text line itself: a synthetic mouse-down in a text
                // view hangs headless CI forever (see `dispatchClick`).
                let targets = [
                    ("above the text", CGPoint(x: pill.midX, y: pill.maxY - 6)),
                    ("on the magnifier", CGPoint(x: pill.minX + 26, y: pill.midY))
                ]
                for (name, screenPoint) in targets {
                    window.makeFirstResponder(nil)
                    dispatchClick(at: window.convertPoint(fromScreen: screenPoint), in: window)
                    #expect(window.firstResponder is NSTextView, "a click \(name) did not focus the field")
                }
            }
        }
    }
}
#endif
