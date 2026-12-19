//
//  GameplayNotationAnnotationViews.swift
//  Virgo
//
//  Created by Codex on 1/5/2026.
//

import SwiftUI
import DrumNotation

/// The app-owned annotation layer painted above `DrumNotationView` (HPA-166
/// Task 7): the localized feel label and per-measure rhythm warnings. Mark
/// positions are already in final sheet coordinates, so the overlay mounts at
/// the same topLeading origin as the package view and applies no translation.
struct GameplayNotationAnnotationOverlay: View, Equatable {
    let annotations: GameplayNotationAnnotations
    let ink: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(annotations.feelMarks) { mark in
                GameplayFeelMarkView(feelMark: mark, ink: ink)
            }
            ForEach(annotations.rhythmWarnings) { warning in
                GameplayRhythmWarningView(warning: warning, ink: ink)
            }
        }
    }
}

struct GameplayFeelMarkView: View, Equatable {
    let feelMark: GameplayFeelMark
    let ink: Color

    var body: some View {
        Text(feelMark.localizedName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink)
            .frame(width: feelMark.size.width, height: feelMark.size.height)
            .position(feelMark.position)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(feelMark.accessibilityLabel)
    }
}

struct GameplayRhythmWarningView: View, Equatable {
    let warning: GameplayRhythmWarning
    let ink: Color

    var body: some View {
        Text(warning.title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .frame(width: warning.size.width, height: warning.size.height, alignment: .leading)
            .position(warning.position)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(warning.accessibilityLabel)
    }
}
