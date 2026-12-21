// Virgo/components/Toybox/Previews/ToyboxGallery.swift
#if DEBUG
import SwiftUI

/// DEBUG-only Toybox gallery container. Later tasks add their own section files
/// and register them here. Never linked from any production screen or launch
/// argument — reachable only from Xcode previews.
struct ToyboxGallery: View {
    var body: some View {
        ScrollView {
            VStack(spacing: ToyboxMetrics.defaultColumnSpacing) {
                ToyboxFoundationsGallerySection()
                ToyboxColorRolesGallerySection()
                ToyboxActionsGallerySection()
                ToyboxControlsGallerySection()
                ToyboxFeedbackGallerySection()
                ToyboxSongPiecesGallerySection()
                ToyboxDisplayGallerySection()
                ToyboxListDetailGallerySection()
            }
            .padding(ToyboxMetrics.defaultColumnSpacing)
        }
        .toyboxSurface()
    }
}
#endif
