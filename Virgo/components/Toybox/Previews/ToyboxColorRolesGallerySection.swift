// Virgo/components/Toybox/Previews/ToyboxColorRolesGallerySection.swift
#if DEBUG
import SwiftUI

/// HPA-1098 colour-roles gallery section: the level, drum and destination
/// candy maps plus the six pale song tints beside one plain card. Rendered by
/// `ToyboxGallery` and rasterized by `ToyboxDesignSystemTests`.
struct ToyboxColorRolesGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            levelSection
            drumSection
            destinationSection
            paleTintSection
        }
    }

    // MARK: - Candy maps

    private var levelSection: some View {
        rolesCard("Levels — Difficulty.toyboxCandy") {
            swatchRow(Difficulty.allCases.map { difficulty in
                RoleSwatch(name: difficulty.rawValue, fill: difficulty.toyboxCandy.color)
            })
        }
    }

    private var drumSection: some View {
        rolesCard("Drums — DrumType.toyboxCandy") {
            swatchRow(DrumType.allCases.map { drum in
                RoleSwatch(name: drum.description, fill: drum.toyboxCandy.color)
            })
        }
    }

    private var destinationSection: some View {
        rolesCard("Destinations — AppDestination.toyboxCandy") {
            swatchRow(AppDestination.allCases.map { destination in
                RoleSwatch(name: destination.title, fill: destination.toyboxCandy.color)
            })
        }
    }

    // MARK: - Pale tints

    private var paleTintSection: some View {
        rolesCard("Pale song tints — ToyboxCard(tint:)") {
            HStack(alignment: .top, spacing: 14) {
                tintTile("Plain", tint: nil)
                ForEach(ToyboxCandy.allCases, id: \.self) { candy in
                    tintTile(candy.displayName, tint: candy)
                }
            }
        }
    }

    private func tintTile(_ name: String, tint: ToyboxCandy?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ToyboxCard(
                shadowOffset: ToyboxMetrics.smallShadow,
                padding: 14,
                tint: tint
            ) {
                Text("Thunder Beat")
                    .font(ToyboxType.button)
                    .foregroundStyle(theme.ink)
                    .frame(width: 112, height: 36)
            }
            Text(name)
                .font(ToyboxType.caption)
                .foregroundStyle(theme.mutedText)
        }
        .padding(.bottom, ToyboxMetrics.sheetShadow)
    }

    // MARK: - Swatches

    private func swatchRow(_ swatches: [RoleSwatch]) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(swatches) { swatch in
                VStack(alignment: .leading, spacing: 12) {
                    Color.clear
                        .frame(width: 96, height: 56)
                        .toyboxSlab(
                            fill: swatch.fill,
                            cornerRadius: ToyboxMetrics.swatchRadius,
                            shadowOffset: ToyboxMetrics.smallShadow
                        )
                    Text(swatch.name)
                        .font(ToyboxType.caption)
                        .foregroundStyle(theme.mutedText)
                }
            }
        }
    }

    // MARK: - Chrome

    private func rolesCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)
                .foregroundStyle(theme.mutedText)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab()
    }
}

private struct RoleSwatch: Identifiable {
    let name: String
    let fill: Color

    var id: String { name }
}

#Preview("Color Roles — Light") {
    ScrollView {
        ToyboxColorRolesGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .environment(\.colorScheme, .light)
    .frame(width: 1280, height: 820)
}

#Preview("Color Roles — Dark") {
    ScrollView {
        ToyboxColorRolesGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .environment(\.colorScheme, .dark)
    .frame(width: 1280, height: 820)
}
#endif
